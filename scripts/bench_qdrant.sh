#!/usr/bin/env bash
# End-to-end Qdrant bench:
#   1. Wipe ./qdrant/ except the binary itself (SERVER_RUNTIME=binary only).
#   2. Start Qdrant (HTTP 6333, gRPC 6334): ./qdrant/qdrant, or
#      $QDRANT_DOCKER_IMAGE when SERVER_RUNTIME=docker.
#   3. For each variant { f32 (no quantization), i8 }:
#        - PUT /collections/<name> with the right config, load HDF5 via
#          ./import/import (HTTP backend), wait until status=green.
#        - For each k in $SEARCH_LIMITS run ./bench/bench (Qdrant
#          backend, gRPC) and save its output to
#          results/<RUN_ID>/qdrant/[<RUN_LABEL>/]<variant>/k=<k>.log.
#        - DELETE the collection between variants so the next round starts
#          clean (otherwise we'd be re-indexing on top of leftover data).
#   4. Stop Qdrant.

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
# NUMA pinning: pin Qdrant + import to one socket and bench to the other so
# the load generator never steals CPU/cache from the server under test.
# Empty = no pinning (single-socket machines, laptops).
SERVER_NUMA_NODE="${SERVER_NUMA_NODE:-}"
LOAD_NUMA_NODE="${LOAD_NUMA_NODE:-}"
# Results go to results/<RUN_ID>/qdrant/[<RUN_LABEL>/]. RUN_ID is one per
# `make` invocation (a whole scenario shares it); a new one is made here when
# the script is run directly. RUN_LABEL is optional.
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_LABEL="${RUN_LABEL:-}"
# binary = ./qdrant/qdrant on the host, docker = $QDRANT_DOCKER_IMAGE.
SERVER_RUNTIME="${SERVER_RUNTIME:-binary}"
QDRANT_DOCKER_IMAGE="${QDRANT_DOCKER_IMAGE:-}"
# Hardware sampler inside bench (k=<k>.hw.csv). Optional with
# SERVER_RUNTIME=binary, always off with SERVER_RUNTIME=docker.
HWMON="${HWMON:-true}"
# Add optimizers_config only when this flag is enabled.
USE_OPTIMIZERS_CONFIG="${QDRANT_USE_OPTIMIZERS_CONFIG:-false}"
# Target number of segments for optimizers_config.default_segment_number.
DEFAULT_SEGMENT_NUMBER="${QDRANT_DEFAULT_SEGMENT_NUMBER:-1}"

QDRANT_COLLECTION="test_collection"
QDRANT_BASE_URL="http://localhost:6333"
GRPC_URL="http://localhost:6334"
IMPORT_BATCH_SIZE="${IMPORT_BATCH_SIZE:-512}"

QDRANT_DIR="$PERF_DIR/qdrant"
QDRANT_BIN="$QDRANT_DIR/qdrant"
IMPORT_BIN="$PERF_DIR/import/import"
BENCH_BIN="$PERF_DIR/bench/bench"

QDRANT_PID=""
QDRANT_CONTAINER=""
RUN_ROOT="$RESULTS_DIR/$RUN_ID/qdrant${RUN_LABEL:+/$RUN_LABEL}"
LOGS_DIR="$RUN_ROOT/logs"

cleanup() {
  if [[ "$SERVER_RUNTIME" == "docker" ]]; then
    stop_container "$QDRANT_CONTAINER" "$LOGS_DIR/qdrant"
  else
    stop_pid "${QDRANT_PID:-}"
  fi
}
trap cleanup EXIT INT TERM

# --- preflight --------------------------------------------------------------
check_server_runtime "$SERVER_RUNTIME"
if [[ "$SERVER_RUNTIME" == "binary" ]]; then
  [[ -x "$QDRANT_BIN" ]] || { echo "ERROR: missing executable $QDRANT_BIN" >&2; exit 1; }
else
  : "${QDRANT_DOCKER_IMAGE:?ERROR: QDRANT_DOCKER_IMAGE is required for SERVER_RUNTIME=docker}"
fi
check_hwmon "$HWMON"
if [[ "$SERVER_RUNTIME" == "docker" && "$HWMON" == "true" ]]; then
  log "hwmon disabled: not used with SERVER_RUNTIME=docker"
  HWMON=false
fi
[[ -x "$IMPORT_BIN" ]] || { echo "ERROR: missing executable $IMPORT_BIN" >&2; exit 1; }
[[ -x "$BENCH_BIN"  ]] || { echo "ERROR: missing executable $BENCH_BIN"  >&2; exit 1; }
[[ -f "$HDF5"       ]] || { echo "ERROR: HDF5 dataset not found at $HDF5" >&2; exit 1; }
if [[ "$USE_OPTIMIZERS_CONFIG" != "true" && "$USE_OPTIMIZERS_CONFIG" != "false" ]]; then
  echo "ERROR: USE_OPTIMIZERS_CONFIG must be 'true' or 'false', got '$USE_OPTIMIZERS_CONFIG'" >&2
  exit 1
fi
if [[ "$USE_OPTIMIZERS_CONFIG" == "true" ]]; then
  if ! [[ "$DEFAULT_SEGMENT_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: DEFAULT_SEGMENT_NUMBER must be a positive integer, got '$DEFAULT_SEGMENT_NUMBER'" >&2
    exit 1
  fi
fi

# Every run gets its own directory; never write over an earlier one.
if [[ -e "$RUN_ROOT" ]]; then
  echo "ERROR: $RUN_ROOT already exists; pick another RUN_ID or RUN_LABEL" >&2
  exit 1
fi

# Resolve NUMA prefixes once. Arrays so the empty case = no prefix.
if [[ "$SERVER_RUNTIME" == "docker" ]]; then
  NUMA_SERVER=()
  read -ra NUMA_DOCKER < <(numa_docker_args "$SERVER_NUMA_NODE")
  [[ ${#NUMA_DOCKER[@]} -gt 0 ]] && log "Qdrant container pinned to NUMA node $SERVER_NUMA_NODE"
else
  NUMA_DOCKER=()
  read -ra NUMA_SERVER < <(numa_prefix "$SERVER_NUMA_NODE")
fi
read -ra NUMA_LOAD   < <(numa_prefix "$LOAD_NUMA_NODE")
[[ ${#NUMA_SERVER[@]} -gt 0 ]] && log "Qdrant pinned to NUMA node $SERVER_NUMA_NODE"
[[ ${#NUMA_LOAD[@]}   -gt 0 ]] && log "Bench/import pinned to NUMA node $LOAD_NUMA_NODE"

# --- 1. clean ---------------------------------------------------------------
log "Results: $RUN_ROOT"
if [[ "$SERVER_RUNTIME" == "binary" ]]; then
  log "Cleaning $QDRANT_DIR (keeping only 'qdrant' binary)"
  clean_dir "$QDRANT_DIR" "qdrant"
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
QDRANT_USE_OPTIMIZERS_CONFIG=$USE_OPTIMIZERS_CONFIG
QDRANT_DEFAULT_SEGMENT_NUMBER=$DEFAULT_SEGMENT_NUMBER
SERVER_RUNTIME=$SERVER_RUNTIME
HWMON=$HWMON
QDRANT_DOCKER_IMAGE=$([[ "$SERVER_RUNTIME" == "docker" ]] && echo "$QDRANT_DOCKER_IMAGE" || true)
EOF

# --- 2. start Qdrant --------------------------------------------------------
if [[ "$SERVER_RUNTIME" == "docker" ]]; then
  log "Starting Qdrant container from $QDRANT_DOCKER_IMAGE"
  QDRANT_CONTAINER="vdb-bench-qdrant"
  # Drop a container left behind by an interrupted run.
  docker rm -f "$QDRANT_CONTAINER" >/dev/null 2>&1 || true
  docker run -d --name "$QDRANT_CONTAINER" \
    "${NUMA_DOCKER[@]}" \
    -p 6333:6333 -p 6334:6334 \
    "$QDRANT_DOCKER_IMAGE" >/dev/null
  log "Qdrant container=$QDRANT_CONTAINER"
else
  log "Starting Qdrant from $QDRANT_DIR"
  (
    cd "$QDRANT_DIR"
    "${NUMA_SERVER[@]}" ./qdrant \
      >"$LOGS_DIR/qdrant.stdout" 2>"$LOGS_DIR/qdrant.stderr" &
    echo $! >"$LOGS_DIR/qdrant.pid"
  )
  QDRANT_PID="$(cat "$LOGS_DIR/qdrant.pid")"
  log "Qdrant pid=$QDRANT_PID"
fi

# Qdrant's root returns version info on HTTP 200 once it's accepting connections.
wait_for_http "$QDRANT_BASE_URL/readyz" "Qdrant HTTP" 60 || \
  wait_for_http "$QDRANT_BASE_URL/"      "Qdrant HTTP" 60

# --- 3. per-variant runs ----------------------------------------------------
build_optimizers_config_block() {
  if [[ "$USE_OPTIMIZERS_CONFIG" != "true" ]]; then
    return 0
  fi
  cat <<EOF
,
  "optimizers_config": {
    "default_segment_number": $DEFAULT_SEGMENT_NUMBER
  }
EOF
}

create_collection_no_quant() {
  log "Creating Qdrant collection '$QDRANT_COLLECTION' (no quantization)"
  local body
  local optimizers_config_block
  optimizers_config_block="$(build_optimizers_config_block)"
  body=$(cat <<EOF
{
  "vectors": { "size": 96, "distance": "Dot" },
  "hnsw_config": {
    "m": 16,
    "ef_construct": 200,
    "full_scan_threshold": 10000,
    "max_indexing_threads": 0,
    "on_disk": false
  }$optimizers_config_block
}
EOF
)
  curl -fsS -X PUT -H 'Content-Type: application/json' \
    -d "$body" "$QDRANT_BASE_URL/collections/$QDRANT_COLLECTION" >/dev/null
}

create_collection_i8() {
  log "Creating Qdrant collection '$QDRANT_COLLECTION' (int8 scalar quantization)"
  local body
  local optimizers_config_block
  optimizers_config_block="$(build_optimizers_config_block)"
  body=$(cat <<EOF
{
  "vectors": { "size": 96, "distance": "Dot" },
  "hnsw_config": {
    "m": 16,
    "ef_construct": 200,
    "full_scan_threshold": 10000,
    "max_indexing_threads": 0,
    "on_disk": false
  },
  "quantization_config": {
    "scalar": {
      "type": "int8",
      "quantile": 0.99,
      "always_ram": true
    }
  }$optimizers_config_block
}
EOF
)
  curl -fsS -X PUT -H 'Content-Type: application/json' \
    -d "$body" "$QDRANT_BASE_URL/collections/$QDRANT_COLLECTION" >/dev/null
}

delete_collection() {
  log "Deleting Qdrant collection '$QDRANT_COLLECTION'"
  curl -fsS -X DELETE -H 'Content-Type: application/json' \
    "$QDRANT_BASE_URL/collections/$QDRANT_COLLECTION" >/dev/null || true
}

import_data() {
  log "Importing HDF5 dataset into Qdrant (batch=$IMPORT_BATCH_SIZE)"
  "${NUMA_LOAD[@]}" "$IMPORT_BIN" "$HDF5" \
    --format hdf5 \
    --dataset train \
    --backend qdrant \
    --base-url "$QDRANT_BASE_URL" \
    --collection "$QDRANT_COLLECTION" \
    --batch-size "$IMPORT_BATCH_SIZE" \
    --quiet \
    | tee "$LOGS_DIR/import.log"
}

run_goose() {
  local variant="$1"
  local out_dir="$RUN_ROOT/$variant"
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
      hw_pid="$QDRANT_PID"
    fi
    log "Goose run: variant=$variant k=$k ef_search=$ef users=$USERS run_time=${RUN_TIME_SECONDS}s"
    BACKEND=qdrant \
    POOL_SOURCE=hdf5 \
    POOL_PATH="$HDF5" \
    POOL_SIZE=100000 \
    POOL_DATASET=train \
    SEARCH_LIMIT="$k" \
    OUTPUT_FORMAT=bin \
    HNSW_EF="$ef" \
    QDRANT_URL="$GRPC_URL" \
    QDRANT_COLLECTION="$QDRANT_COLLECTION" \
    USERS="$USERS" \
    RUN_TIME_SECONDS="$RUN_TIME_SECONDS" \
    HW_METRICS_PATH="$hw_path" \
    HW_SERVER_PID="$hw_pid" \
      "${NUMA_LOAD[@]}" "$BENCH_BIN" --host "$GRPC_URL" --hatch-rate "$USERS" \
      2>&1 | tee "$out_file" || true
  done
}

# Variant 1: no quantization
create_collection_no_quant
import_data
wait_for_qdrant_green "$QDRANT_BASE_URL" "$QDRANT_COLLECTION"
log "Cooldown ${COOLDOWN_SECONDS}s — letting CPU settle after index build"
sleep "$COOLDOWN_SECONDS"
run_goose "f32"

# Variant 2: int8 scalar quantization — start from a clean collection.
delete_collection
create_collection_i8
import_data
wait_for_qdrant_green "$QDRANT_BASE_URL" "$QDRANT_COLLECTION"
log "Cooldown ${COOLDOWN_SECONDS}s — letting CPU settle after index build"
sleep "$COOLDOWN_SECONDS"
run_goose "i8"

log "Qdrant bench complete. Results: $RUN_ROOT/"
