#!/usr/bin/env bash
# End-to-end Casper bench:
#   1. Wipe ./casper/ except the binary itself (SERVER_RUNTIME=binary only).
#   2. Start Casper (HTTP 7222): ./casper/casper, or $CASPER_DOCKER_IMAGE
#      when SERVER_RUNTIME=docker.
#   3. For each quantization { f32, i8 }:
#        - DELETE the collection (if any) and create it with the index schema
#          for that quantization (the schema is fixed at creation).
#        - Import HDF5 via ./import/import, POST /index/start, wait until
#          index.state is ready.
#        - For each k in $SEARCH_LIMITS run ./bench/bench and save its output
#          to results/<RUN_ID>/casper/[<RUN_LABEL>/]<quant>/k=<k>.log.
#   4. Stop Casper.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PERF_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$SCRIPT_DIR/common.sh"

HDF5="${HDF5:-$PERF_DIR/deep-image-96-angular.hdf5}"
RESULTS_DIR="${RESULTS_DIR:-$PERF_DIR/results}"
USERS="${USERS:-32}"
RUN_TIME_SECONDS="${RUN_TIME_SECONDS:-90}"
SEARCH_LIMITS="${SEARCH_LIMITS:-10 100 1000}"
EF_SEARCH="${EF_SEARCH:-10 100 1000}"
# Pause after index build so CPU temperature settles before load test
COOLDOWN_SECONDS="${COOLDOWN_SECONDS:-60}"
# NUMA pinning: pin Casper + import to one socket and bench to the other so
# the load generator never steals CPU/cache from the server under test.
# Empty = no pinning (single-socket machines, laptops).
SERVER_NUMA_NODE="${SERVER_NUMA_NODE:-}"
LOAD_NUMA_NODE="${LOAD_NUMA_NODE:-}"
# Results go to results/<RUN_ID>/casper/[<RUN_LABEL>/]. RUN_ID is one per
# `make` invocation (a whole scenario shares it); a new one is made here when
# the script is run directly. RUN_LABEL is optional.
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_LABEL="${RUN_LABEL:-}"
# binary = ./casper/casper on the host, docker = $CASPER_DOCKER_IMAGE.
SERVER_RUNTIME="${SERVER_RUNTIME:-binary}"
CASPER_DOCKER_IMAGE="${CASPER_DOCKER_IMAGE:-}"
# Hardware sampler inside bench (k=<k>.hw.csv). Optional with
# SERVER_RUNTIME=binary, always off with SERVER_RUNTIME=docker.
HWMON="${HWMON:-true}"

CASPER_COLLECTION="test_collection"
DIM=96
MAX_SIZE=10000000
CASPER_BASE_URL="http://localhost:7222"

CASPER_DIR="$PERF_DIR/casper"
CASPER_BIN="$CASPER_DIR/casper"
IMPORT_BIN="$PERF_DIR/import/import"
BENCH_BIN="$PERF_DIR/bench/bench"

CASPER_PID=""
CASPER_CONTAINER=""
RUN_ROOT="$RESULTS_DIR/$RUN_ID/casper${RUN_LABEL:+/$RUN_LABEL}"
LOGS_DIR="$RUN_ROOT/logs"

cleanup() {
  if [[ "$SERVER_RUNTIME" == "docker" ]]; then
    stop_container "$CASPER_CONTAINER" "$LOGS_DIR/casper"
  else
    stop_pid "${CASPER_PID:-}"
  fi
}
trap cleanup EXIT INT TERM

# --- preflight --------------------------------------------------------------
check_server_runtime "$SERVER_RUNTIME"
if [[ "$SERVER_RUNTIME" == "binary" ]]; then
  [[ -x "$CASPER_BIN" ]] || { echo "ERROR: missing executable $CASPER_BIN" >&2; exit 1; }
else
  : "${CASPER_DOCKER_IMAGE:?ERROR: CASPER_DOCKER_IMAGE is required for SERVER_RUNTIME=docker}"
fi
check_hwmon "$HWMON"
if [[ "$SERVER_RUNTIME" == "docker" && "$HWMON" == "true" ]]; then
  log "hwmon disabled: not used with SERVER_RUNTIME=docker"
  HWMON=false
fi
[[ -x "$IMPORT_BIN" ]] || { echo "ERROR: missing executable $IMPORT_BIN" >&2; exit 1; }
[[ -x "$BENCH_BIN"  ]] || { echo "ERROR: missing executable $BENCH_BIN"  >&2; exit 1; }
[[ -f "$HDF5"       ]] || { echo "ERROR: HDF5 dataset not found at $HDF5" >&2; exit 1; }
: "${LICENSE_TOKEN:?ERROR: LICENSE_TOKEN env var is required}"

# Every run gets its own directory; never write over an earlier one.
if [[ -e "$RUN_ROOT" ]]; then
  echo "ERROR: $RUN_ROOT already exists; pick another RUN_ID or RUN_LABEL" >&2
  exit 1
fi

# Resolve NUMA prefixes once. Arrays so the empty case = no prefix.
if [[ "$SERVER_RUNTIME" == "docker" ]]; then
  NUMA_SERVER=()
  read -ra NUMA_DOCKER < <(numa_docker_args "$SERVER_NUMA_NODE")
  [[ ${#NUMA_DOCKER[@]} -gt 0 ]] && log "Casper container pinned to NUMA node $SERVER_NUMA_NODE"
else
  NUMA_DOCKER=()
  read -ra NUMA_SERVER < <(numa_prefix "$SERVER_NUMA_NODE")
fi
read -ra NUMA_LOAD   < <(numa_prefix "$LOAD_NUMA_NODE")
[[ ${#NUMA_SERVER[@]} -gt 0 ]] && log "Casper pinned to NUMA node $SERVER_NUMA_NODE"
[[ ${#NUMA_LOAD[@]}   -gt 0 ]] && log "Bench/import pinned to NUMA node $LOAD_NUMA_NODE"

# --- 1. clean ---------------------------------------------------------------
log "Results: $RUN_ROOT"
if [[ "$SERVER_RUNTIME" == "binary" ]]; then
  log "Cleaning $CASPER_DIR (keeping only 'casper' binary)"
  clean_dir "$CASPER_DIR" "casper"
fi

mkdir -p "$LOGS_DIR"
write_host_info "$RUN_ROOT/hardware.txt"
log "Host info: $RUN_ROOT/hardware.txt"
cat >"$RUN_ROOT/run.env" <<EOF
RUN_ID=$RUN_ID
RUN_LABEL=$RUN_LABEL
USERS=$USERS
RUN_TIME_SECONDS=$RUN_TIME_SECONDS
SEARCH_LIMITS=$SEARCH_LIMITS
EF_SEARCH=$EF_SEARCH
SERVER_NUMA_NODE=$SERVER_NUMA_NODE
LOAD_NUMA_NODE=$LOAD_NUMA_NODE
SERVER_RUNTIME=$SERVER_RUNTIME
HWMON=$HWMON
CASPER_DOCKER_IMAGE=$([[ "$SERVER_RUNTIME" == "docker" ]] && echo "$CASPER_DOCKER_IMAGE" || true)
EOF

# --- 2. start Casper --------------------------------------------------------
if [[ "$SERVER_RUNTIME" == "docker" ]]; then
  log "Starting Casper container from $CASPER_DOCKER_IMAGE"
  CASPER_CONTAINER="vdb-bench-casper"
  # Drop a container left behind by an interrupted run.
  docker rm -f "$CASPER_CONTAINER" >/dev/null 2>&1 || true
  # Same as the README's `docker run`, minus `-v casper-storage:/storage`:
  # without a volume /storage lives in the container and goes with `docker rm`,
  # so every run starts empty. The name is prefixed so `rm -f` above never
  # hits a user's own `casper` container.
  docker run -d --name "$CASPER_CONTAINER" \
    "${NUMA_DOCKER[@]}" \
    -p 7222:7222 -p 7223:7223 -p 7224:7224 \
    -e LICENSE_TOKEN="$LICENSE_TOKEN" \
    -e RUST_LOG="${RUST_LOG:-info}" \
    "$CASPER_DOCKER_IMAGE" >/dev/null
  log "Casper container=$CASPER_CONTAINER"
else
  log "Starting Casper from $CASPER_DIR"
  (
    cd "$CASPER_DIR"
    LICENSE_TOKEN="$LICENSE_TOKEN" RUST_LOG="${RUST_LOG:-info}" \
      "${NUMA_SERVER[@]}" ./casper \
        >"$LOGS_DIR/casper.stdout" 2>"$LOGS_DIR/casper.stderr" &
    echo $! >"$LOGS_DIR/casper.pid"
  )
  CASPER_PID="$(cat "$LOGS_DIR/casper.pid")"
  log "Casper pid=$CASPER_PID"
fi

wait_for_http "$CASPER_BASE_URL/health" "Casper HTTP" 60

# --- 3. per-quantization runs ----------------------------------------------
# The index schema (incl. quantization) is fixed when the collection is
# created, so each quantization gets a fresh collection and its own import.
create_collection() {
  local quant="$1"
  local body
  body=$(cat <<EOF
{
  "dim": $DIM,
  "max_size": $MAX_SIZE,
  "index": {
    "hnsw": {
      "metric": "inner-product",
      "quantization": "$quant",
      "m": 16,
      "m0": 32,
      "ef_construction": 200
    },
    "normalization": true
  }
}
EOF
)
  log "Creating collection '$CASPER_COLLECTION' (dim=$DIM, max_size=$MAX_SIZE, quant=$quant)"
  curl -fsS -X POST -H 'Content-Type: application/json' \
    -d "$body" "$CASPER_BASE_URL/collection/$CASPER_COLLECTION" >/dev/null
}

delete_collection() {
  log "Deleting existing collection (if any)"
  curl -fsS -X DELETE "$CASPER_BASE_URL/collection/$CASPER_COLLECTION" >/dev/null || true
}

import_data() {
  local quant="$1"
  log "Importing HDF5 dataset into Casper (this may take a while)"
  "${NUMA_LOAD[@]}" "$IMPORT_BIN" "$HDF5" \
    --format hdf5 \
    --dataset train \
    --base-url "$CASPER_BASE_URL" \
    --collection "$CASPER_COLLECTION" \
    --quiet \
    | tee "$LOGS_DIR/import-$quant.log"
}

build_index() {
  local quant="$1"
  log "Starting $quant index build"
  curl -fsS -X POST "$CASPER_BASE_URL/collection/$CASPER_COLLECTION/index/start" >/dev/null
  wait_for_casper_index "$CASPER_BASE_URL" "$CASPER_COLLECTION"
  log "Cooldown ${COOLDOWN_SECONDS}s — letting CPU settle after index build"
  sleep "$COOLDOWN_SECONDS"
}

run_goose() {
  local quant="$1"
  local out_dir="$RUN_ROOT/$quant"
  local limits=()
  local ef_values=()
  mkdir -p "$out_dir"
  read -ra limits <<< "$SEARCH_LIMITS"
  read -ra ef_values <<< "$EF_SEARCH"
  if [[ ${#limits[@]} -ne ${#ef_values[@]} ]]; then
    echo "ERROR: SEARCH_LIMITS and EF_SEARCH must have the same number of values" >&2
    echo "  SEARCH_LIMITS='$SEARCH_LIMITS'" >&2
    echo "  EF_SEARCH='$EF_SEARCH'" >&2
    exit 1
  fi
  for i in "${!limits[@]}"; do
    local k="${limits[$i]}"
    local ef="${ef_values[$i]}"
    local out_file="$out_dir/k=${k}.log"
    # Empty HW_METRICS_PATH turns the sampler off in bench.
    local hw_path=""
    local hw_pid=""
    if [[ "$HWMON" == "true" ]]; then
      hw_path="$out_dir/k=${k}.hw.csv"
      hw_pid="$CASPER_PID"
    fi
    log "Goose run: quant=$quant k=$k ef_search=$ef users=$USERS run_time=${RUN_TIME_SECONDS}s"
    POOL_SOURCE=hdf5 \
    POOL_PATH="$HDF5" \
    POOL_SIZE=100000 \
    POOL_DATASET=train \
    SEARCH_LIMIT="$k" \
    HNSW_EF="$ef" \
    CASPER_COLLECTION="$CASPER_COLLECTION" \
    OUTPUT_FORMAT=bin \
    USERS="$USERS" \
    RUN_TIME_SECONDS="$RUN_TIME_SECONDS" \
    HW_METRICS_PATH="$hw_path" \
    HW_SERVER_PID="$hw_pid" \
      "${NUMA_LOAD[@]}" "$BENCH_BIN" --host "$CASPER_BASE_URL" --hatch-rate "$USERS" \
      2>&1 | tee "$out_file" || true
  done
}

for quant in f32 i8; do
  delete_collection
  create_collection "$quant"
  import_data "$quant"
  build_index "$quant"
  run_goose "$quant"
done

log "Casper bench complete. Results: $RUN_ROOT/"
