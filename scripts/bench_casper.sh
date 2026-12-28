#!/usr/bin/env bash
# End-to-end Casper bench:
#   1. Wipe ./casper/ except the binary itself (SERVER_RUNTIME=binary only).
#   2. Start Casper (HTTP 7222): ./casper/casper, or $CASPER_DOCKER_IMAGE
#      when SERVER_RUNTIME=docker.
#   3. For $QUANTIZATION, f32 or i8:
#        - Create the collection with the index schema for that quantization
#          (the schema is fixed at creation). The body is
#          scenarios/<dataset>/casper/<f32|i8>.json, copied to create_collection.json.
#        - Import HDF5 via ./bin/import, POST /index/start, wait until
#          index.state is ready.
#        - For each number of users in $USERS, on that one index: save
#          GET /collections/{name} to collection.json, then for each k in
#          $SEARCH_LIMITS run ./bin/bench and save its output to
#          results/<RUN_ID>/<dataset>/casper@<version>/[<scenario>/]users-<n>/k=<k>/bench.log.
#   4. Stop Casper.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PERF_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$SCRIPT_DIR/common.sh"

HDF5="${HDF5:-$PERF_DIR/deep-image-96-angular.hdf5}"
# The file name is the name of the dataset: it picks the collection settings
# (scenarios/<dataset>/) and the results directory.
DATASET="$(basename "$HDF5")"
# Version of the server under test, checked once it has started.
CASPER_VERSION="${CASPER_VERSION:?ERROR: CASPER_VERSION env var is required}"
CASPER_VERSION="${CASPER_VERSION#v}"
RESULTS_DIR="${RESULTS_DIR:-$PERF_DIR/results}"
# One or more numbers of users, e.g. "32 64 128". All of them are measured on
# the same index, built once.
USERS="${USERS:-32}"
# f32 (no quantization) or i8. One run builds one collection.
QUANTIZATION="${QUANTIZATION:-f32}"
RUN_TIME_SECONDS="${RUN_TIME_SECONDS:-90}"
SEARCH_LIMITS="${SEARCH_LIMITS:-10 100 1000}"
EF_SEARCH="${EF_SEARCH:-10 100 1000}"
# Split of the HDF5 file the search queries are taken from: train (the vectors that
# are in the index) or test (vectors that are not).
QUERIES_FROM="${QUERIES_FROM:-train}"
# true = measure recall of the index before the load. How the ground truth is
# built (GT_*) is in scenarios/<dataset>/dataset.mk; it is kept in $GT_DIR.
RECALL="${RECALL:-false}"
# true = write new vectors during the load: $WRITE_RPS requests a second (100 by
# default) of $WRITE_BATCH_SIZE vectors each (1 by default), with ids from
# $WRITE_FIRST_ID (1000000000 by default); every next load (each k of each
# USERS) starts $WRITE_IDS_PER_RUN ids further (100000000 by default). Any of
# them without WRITES=true is an error.
WRITES="${WRITES:-false}"
WRITE_RPS="${WRITE_RPS:-}"
WRITE_BATCH_SIZE="${WRITE_BATCH_SIZE:-}"
WRITE_FIRST_ID="${WRITE_FIRST_ID:-}"
WRITE_IDS_PER_RUN="${WRITE_IDS_PER_RUN:-}"
GT_DIR="${GT_DIR:-$PERF_DIR/gt}"
GT_METRIC="${GT_METRIC:-}"
GT_NORMALIZATION="${GT_NORMALIZATION:-}"
GT_QUERIES="${GT_QUERIES:-}"
GT_K="${GT_K:-}"
# Pause before every load: after the index build, between two k and between two
# USERS values, so that the CPU temperature settles
COOLDOWN_SECONDS="${COOLDOWN_SECONDS:-90}"
# NUMA pinning: pin Casper + import to one socket and bench to the other so
# the load generator never steals CPU/cache from the server under test.
# Empty = no pinning (single-socket machines, laptops).
SERVER_NUMA_NODE="${SERVER_NUMA_NODE:-}"
LOAD_NUMA_NODE="${LOAD_NUMA_NODE:-}"
# Everything goes to results/<RUN_ID>/<dataset>/casper@<version>/[<SCENARIO>/]: the
# results to users-<n>/, the server and import logs to logs/. RUN_ID is one per
# `make` invocation (all its scenarios share it); a new one is made here when
# the script is run directly. SCENARIO is set by `make scenario <name>`, empty
# otherwise. RUN_LABEL is an optional note, kept in run.env.
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_LABEL="${RUN_LABEL:-}"
SCENARIO="${SCENARIO:-}"
# binary = ./casper/casper on the host, docker = $CASPER_DOCKER_IMAGE.
SERVER_RUNTIME="${SERVER_RUNTIME:-binary}"
CASPER_DOCKER_IMAGE="${CASPER_DOCKER_IMAGE:-}"
# Hardware sampler inside bench (k=<k>/hw.csv). Optional with
# SERVER_RUNTIME=binary, always off with SERVER_RUNTIME=docker.
HWMON="${HWMON:-true}"
# true = set the limit of open files (ulimit -n) to $ULIMIT for the server
# and the bench, false = keep that of the shell.
SET_ULIMIT="${SET_ULIMIT:-false}"
ULIMIT="${ULIMIT:-}"

CASPER_COLLECTION="test_collection"
CASPER_BASE_URL="http://localhost:7222"
IMPORT_BATCH_SIZE="${IMPORT_BATCH_SIZE:-500}"

CASPER_DIR="$PERF_DIR/casper"
CASPER_BIN="$CASPER_DIR/casper"
IMPORT_BIN="$PERF_DIR/bin/import"
UTILS_BIN="$PERF_DIR/bin/utils"
# Body of the create collection request, sent as it is.
COLLECTION_FILE="$PERF_DIR/scenarios/$DATASET/casper/$QUANTIZATION.json"
if [[ "$WRITES" == "true" ]]; then
  # With a max_size that leaves room for the vectors written during the load.
  COLLECTION_FILE="${COLLECTION_FILE%.json}-write.json"
fi
BENCH_BIN="$PERF_DIR/bin/bench"

CASPER_PID=""
CASPER_CONTAINER=""
RUN_DIR="$RESULTS_DIR/$RUN_ID/$DATASET/casper@$CASPER_VERSION${SCENARIO:+/$SCENARIO}"
LOGS_DIR="$RUN_DIR/logs"
read -ra USERS_LIST <<< "$USERS"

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
apply_ulimit "$SET_ULIMIT" "$ULIMIT"
check_quantization "$QUANTIZATION"
check_queries_from "$QUERIES_FROM"
check_recall "$RECALL"
check_writes "$WRITES" "$WRITE_RPS" "$WRITE_BATCH_SIZE" "$WRITE_FIRST_ID" "$WRITE_IDS_PER_RUN"
if [[ "$WRITES" == "true" ]]; then
  WRITE_RPS="${WRITE_RPS:-100}"
  WRITE_BATCH_SIZE="${WRITE_BATCH_SIZE:-1}"
  WRITE_FIRST_ID="${WRITE_FIRST_ID:-$DEFAULT_WRITE_FIRST_ID}"
  WRITE_IDS_PER_RUN="${WRITE_IDS_PER_RUN:-$DEFAULT_WRITE_IDS_PER_RUN}"
fi
# First id of the next load's writes: every load (each k of each USERS, all on one
# collection) takes WRITE_IDS_PER_RUN ids of its own. Unused without WRITES=true.
NEXT_WRITE_ID="${WRITE_FIRST_ID:-$DEFAULT_WRITE_FIRST_ID}"
if [[ "$SERVER_RUNTIME" == "docker" && "$HWMON" == "true" ]]; then
  log "hwmon disabled: not used with SERVER_RUNTIME=docker"
  HWMON=false
fi
[[ -x "$IMPORT_BIN" ]] || { echo "ERROR: missing executable $IMPORT_BIN" >&2; exit 1; }
[[ -x "$UTILS_BIN" ]] || { echo "ERROR: missing executable $UTILS_BIN" >&2; exit 1; }
[[ -x "$BENCH_BIN"  ]] || { echo "ERROR: missing executable $BENCH_BIN"  >&2; exit 1; }
[[ -f "$HDF5"       ]] || { echo "ERROR: HDF5 dataset not found at $HDF5" >&2; exit 1; }
check_collection_file "$COLLECTION_FILE"
: "${LICENSE_TOKEN:?ERROR: LICENSE_TOKEN env var is required}"

check_users ${USERS_LIST[@]+"${USERS_LIST[@]}"}
# Every run gets its own directory; never write over an earlier one.
check_run_dir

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
log "Results: $RUN_DIR (quantization: $QUANTIZATION, users: ${USERS_LIST[*]})"
if [[ "$SERVER_RUNTIME" == "binary" ]]; then
  log "Cleaning $CASPER_DIR (keeping only 'casper' binary)"
  clean_dir "$CASPER_DIR" "casper"
fi

mkdir -p "$LOGS_DIR"
BENCH_VERSION="$(bench_version "$PERF_DIR")"
log "Bench version: $BENCH_VERSION"
write_machine_info "$RESULTS_DIR/$RUN_ID/hardware"
write_host_info "$RUN_DIR/hardware.txt"
printf '%s\n' "$BENCH_VERSION" >"$RUN_DIR/bench_version.txt"
cp "$COLLECTION_FILE" "$RUN_DIR/create_collection.json"
cat >"$RUN_DIR/run.env" <<EOF
RUN_ID=$RUN_ID
SCENARIO=$SCENARIO
RUN_LABEL=$RUN_LABEL
DATASET=$DATASET
CASPER_VERSION=$CASPER_VERSION
QUANTIZATION=$QUANTIZATION
USERS=$USERS
RUN_TIME_SECONDS=$RUN_TIME_SECONDS
SEARCH_LIMITS=$SEARCH_LIMITS
EF_SEARCH=$EF_SEARCH
QUERIES_FROM=$QUERIES_FROM
RECALL=$RECALL
WRITES=$WRITES
WRITE_RPS=$WRITE_RPS
WRITE_BATCH_SIZE=$WRITE_BATCH_SIZE
WRITE_FIRST_ID=$WRITE_FIRST_ID
WRITE_IDS_PER_RUN=$WRITE_IDS_PER_RUN
GT_METRIC=$GT_METRIC
GT_NORMALIZATION=$GT_NORMALIZATION
GT_QUERIES=$GT_QUERIES
GT_K=$GT_K
SERVER_NUMA_NODE=$SERVER_NUMA_NODE
LOAD_NUMA_NODE=$LOAD_NUMA_NODE
SERVER_RUNTIME=$SERVER_RUNTIME
HWMON=$HWMON
SET_ULIMIT=$SET_ULIMIT
ULIMIT=$ULIMIT
CASPER_DOCKER_IMAGE=$([[ "$SERVER_RUNTIME" == "docker" ]] && echo "$CASPER_DOCKER_IMAGE" || true)
EOF

# Before the server starts: the search takes the whole machine.
if [[ "$RECALL" == "true" ]]; then
  compute_ground_truth 2>&1 | tee "$LOGS_DIR/recall.log"
fi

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
    ${ULIMIT_DOCKER[@]+"${ULIMIT_DOCKER[@]}"} \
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
check_server_version casper "$CASPER_VERSION" "$CASPER_CONTAINER"

# --- 3. collection, index, load ---------------------------------------------
create_collection() {
  log "Creating collection '$CASPER_COLLECTION' from $COLLECTION_FILE"
  curl -fsS -X POST -H 'Content-Type: application/json' \
    --data-binary "@$COLLECTION_FILE" \
    "$CASPER_BASE_URL/collection/$CASPER_COLLECTION" >/dev/null
}

import_data() {
  log "Importing HDF5 dataset into Casper (this may take a while)"
  "${NUMA_LOAD[@]}" "$IMPORT_BIN" "$HDF5" \
    --format hdf5 \
    --dataset train \
    --base-url "$CASPER_BASE_URL" \
    --collection "$CASPER_COLLECTION" \
    --batch-size "$IMPORT_BATCH_SIZE" \
    --quiet \
    | tee "$LOGS_DIR/import.log"
}

build_index() {
  log "Starting $QUANTIZATION index build"
  curl -fsS -X POST "$CASPER_BASE_URL/collection/$CASPER_COLLECTION/index/start" >/dev/null
  log "Waiting for the $QUANTIZATION index to be ready"
  "$UTILS_BIN" wait-ready --backend casper --base-url "$CASPER_BASE_URL" --collection "$CASPER_COLLECTION"
  if [[ "$RECALL" == "true" ]]; then
    measure_recall casper "$CASPER_BASE_URL" "$CASPER_COLLECTION"
  fi
  log "Cooldown ${COOLDOWN_SECONDS}s — letting CPU settle after index build"
  sleep "$COOLDOWN_SECONDS"
}

run_goose() {
  local users="$1"
  local out_dir
  out_dir="$RUN_DIR/users-$users"
  local limits=()
  local ef_values=()
  read -ra limits <<< "$SEARCH_LIMITS"
  read -ra ef_values <<< "$EF_SEARCH"
  if [[ ${#limits[@]} -ne ${#ef_values[@]} ]]; then
    echo "ERROR: SEARCH_LIMITS and EF_SEARCH must have the same number of values" >&2
    echo "  SEARCH_LIMITS='$SEARCH_LIMITS'" >&2
    echo "  EF_SEARCH='$EF_SEARCH'" >&2
    exit 1
  fi
  mkdir -p "$out_dir"
  save_collection_info casper "$CASPER_BASE_URL" "$CASPER_COLLECTION" "$out_dir/collection.json"
  local i
  for i in "${!limits[@]}"; do
    if ((i > 0)); then
      log "Cooldown ${COOLDOWN_SECONDS}s — before the next k"
      sleep "$COOLDOWN_SECONDS"
    fi
    local k="${limits[$i]}"
    local ef="${ef_values[$i]}"
    # Everything about this k goes to its own directory.
    local k_dir="$out_dir/k=${k}"
    mkdir -p "$k_dir"
    local out_file="$k_dir/bench.log"
    # Empty HW_METRICS_PATH turns the sampler off in bench.
    local hw_path=""
    local hw_pid=""
    # 0 turns the writes off in bench.
    local write_rps=0
    local write_batch_size=1
    # What the engine says during the load, sampled by bench. Empty = off.
    local stats_path=""
    if [[ "$WRITES" == "true" ]]; then
      write_rps="$WRITE_RPS"
      write_batch_size="$WRITE_BATCH_SIZE"
      stats_path="$k_dir/collection.jsonl"
    fi
    if [[ "$HWMON" == "true" ]]; then
      hw_path="$k_dir/hw.csv"
      hw_pid="$CASPER_PID"
    fi
    log "Goose run: quantization=$QUANTIZATION k=$k ef_search=$ef queries=$QUERIES_FROM users=$users run_time=${RUN_TIME_SECONDS}s"
    POOL_SOURCE=hdf5 \
    POOL_PATH="$HDF5" \
    POOL_SIZE=100000 \
    POOL_DATASET="$QUERIES_FROM" \
    SEARCH_LIMIT="$k" \
    HNSW_EF="$ef" \
    CASPER_COLLECTION="$CASPER_COLLECTION" \
    OUTPUT_FORMAT=bin \
    USERS="$users" \
    RUN_TIME_SECONDS="$RUN_TIME_SECONDS" \
    WRITE_RPS="$write_rps" \
    WRITE_BATCH_SIZE="$write_batch_size" \
    WRITE_FIRST_ID="$NEXT_WRITE_ID" \
    STATS_URL="$CASPER_BASE_URL/collections/$CASPER_COLLECTION" \
    STATS_PATH="$stats_path" \
    HW_METRICS_PATH="$hw_path" \
    HW_SERVER_PID="$hw_pid" \
      "${NUMA_LOAD[@]}" "$BENCH_BIN" --host "$CASPER_BASE_URL" --hatch-rate "$users" \
      2>&1 | tee "$out_file" || true
    if [[ "$WRITES" == "true" ]]; then
      NEXT_WRITE_ID=$((NEXT_WRITE_ID + WRITE_IDS_PER_RUN))
      save_collection_info casper "$CASPER_BASE_URL" "$CASPER_COLLECTION" "$k_dir/collection.json"
    fi
  done
}

# Every USERS value, one after another, against the index just built.
run_goose_all_users() {
  local i
  for i in "${!USERS_LIST[@]}"; do
    if ((i > 0)); then
      log "Cooldown ${COOLDOWN_SECONDS}s — before the next number of users"
      sleep "$COOLDOWN_SECONDS"
    fi
    run_goose "${USERS_LIST[$i]}"
  done
}

create_collection
import_data
build_index
run_goose_all_users

log "Casper bench complete. Results: $RUN_DIR/"
