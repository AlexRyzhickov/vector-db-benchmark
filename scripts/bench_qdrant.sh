#!/usr/bin/env bash
# End-to-end Qdrant bench:
#   1. Wipe ./qdrant/ except the binary itself (SERVER_RUNTIME=binary only).
#   2. Start Qdrant (HTTP 6333, gRPC 6334): ./qdrant/qdrant, or
#      $QDRANT_DOCKER_IMAGE when SERVER_RUNTIME=docker.
#   3. For $QUANTIZATION, f32 (no quantization) or i8:
#        - PUT /collections/<name> with scenarios/<dataset>/qdrant/<f32|i8>.json or
#          <f32|i8>-segments-<n>.json as the body (copied to
#          create_collection.json), load HDF5 via
#          ./bin/import (HTTP backend), wait until status=green; with
#          one target segment, until one segment holds all points, indexed.
#        - For each number of users in $USERS, on that one collection: save
#          GET /collections/{name} to collection.json, then for each k in
#          $SEARCH_LIMITS run ./bin/bench (Qdrant backend, gRPC) and save
#          its output to
#          results/<RUN_ID>/<dataset>/qdrant@<version>/[<scenario>/]users-<n>/k=<k>/bench.log.
#   4. Stop Qdrant.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PERF_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$SCRIPT_DIR/common.sh"

HDF5="${HDF5:-$PERF_DIR/deep-image-96-angular.hdf5}"
# The file name is the name of the dataset: it picks the collection settings
# (scenarios/<dataset>/) and the results directory.
DATASET="$(basename "$HDF5")"
# Version of the server under test, checked once it has started.
QDRANT_VERSION="${QDRANT_VERSION:?ERROR: QDRANT_VERSION env var is required}"
QDRANT_VERSION="${QDRANT_VERSION#v}"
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
# NUMA pinning: pin Qdrant + import to one socket and bench to the other so
# the load generator never steals CPU/cache from the server under test.
# Empty = no pinning (single-socket machines, laptops).
SERVER_NUMA_NODE="${SERVER_NUMA_NODE:-}"
LOAD_NUMA_NODE="${LOAD_NUMA_NODE:-}"
# Everything goes to results/<RUN_ID>/<dataset>/qdrant@<version>/[<SCENARIO>/]: the
# results to users-<n>/, the server and import logs to logs/. RUN_ID is one per
# `make` invocation (all its scenarios share it); a new one is made here when
# the script is run directly. SCENARIO is set by `make scenario <name>`, empty
# otherwise. RUN_LABEL is an optional note, kept in run.env.
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)}"
RUN_LABEL="${RUN_LABEL:-}"
SCENARIO="${SCENARIO:-}"
# binary = ./qdrant/qdrant on the host, docker = $QDRANT_DOCKER_IMAGE.
SERVER_RUNTIME="${SERVER_RUNTIME:-binary}"
QDRANT_DOCKER_IMAGE="${QDRANT_DOCKER_IMAGE:-}"
# Hardware sampler inside bench (k=<k>/hw.csv). Optional with
# SERVER_RUNTIME=binary, always off with SERVER_RUNTIME=docker.
HWMON="${HWMON:-true}"
# true = set the limit of open files (ulimit -n) to $ULIMIT for the server
# and the bench, false = keep that of the shell.
SET_ULIMIT="${SET_ULIMIT:-false}"
ULIMIT="${ULIMIT:-}"
# Create the collection with optimizers_config, from <f32|i8>-segments-<n>.json
# instead of <f32|i8>.json, only when this flag is enabled.
USE_OPTIMIZERS_CONFIG="${QDRANT_USE_OPTIMIZERS_CONFIG:-false}"
# Target number of segments, <n> in the file name. A new one needs its own files.
# With one, max_segment_size (KB) is above the whole train split (~3.75M KB): by
# default a segment is capped per indexing thread, and one target segment ends up
# as several.
DEFAULT_SEGMENT_NUMBER="${QDRANT_DEFAULT_SEGMENT_NUMBER:-1}"

QDRANT_COLLECTION="test_collection"
QDRANT_BASE_URL="http://localhost:6333"
GRPC_URL="http://localhost:6334"
IMPORT_BATCH_SIZE="${IMPORT_BATCH_SIZE:-500}"

QDRANT_DIR="$PERF_DIR/qdrant"
QDRANT_BIN="$QDRANT_DIR/qdrant"
IMPORT_BIN="$PERF_DIR/bin/import"
UTILS_BIN="$PERF_DIR/bin/utils"
# Body of the create collection request, sent as it is.
COLLECTION_FILE="$PERF_DIR/scenarios/$DATASET/qdrant/$QUANTIZATION.json"
if [[ "$USE_OPTIMIZERS_CONFIG" == "true" ]]; then
  COLLECTION_FILE="${COLLECTION_FILE%.json}-segments-$DEFAULT_SEGMENT_NUMBER.json"
fi
BENCH_BIN="$PERF_DIR/bin/bench"

QDRANT_PID=""
QDRANT_CONTAINER=""
RUN_DIR="$RESULTS_DIR/$RUN_ID/$DATASET/qdrant@$QDRANT_VERSION${SCENARIO:+/$SCENARIO}"
LOGS_DIR="$RUN_DIR/logs"
read -ra USERS_LIST <<< "$USERS"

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

check_collection_file "$COLLECTION_FILE"

check_users ${USERS_LIST[@]+"${USERS_LIST[@]}"}
# Every run gets its own directory; never write over an earlier one.
check_run_dir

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
log "Results: $RUN_DIR (quantization: $QUANTIZATION, users: ${USERS_LIST[*]})"
if [[ "$SERVER_RUNTIME" == "binary" ]]; then
  log "Cleaning $QDRANT_DIR (keeping only 'qdrant' binary)"
  clean_dir "$QDRANT_DIR" "qdrant"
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
QDRANT_VERSION=$QDRANT_VERSION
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
QDRANT_USE_OPTIMIZERS_CONFIG=$USE_OPTIMIZERS_CONFIG
QDRANT_DEFAULT_SEGMENT_NUMBER=$DEFAULT_SEGMENT_NUMBER
SERVER_RUNTIME=$SERVER_RUNTIME
HWMON=$HWMON
SET_ULIMIT=$SET_ULIMIT
ULIMIT=$ULIMIT
QDRANT_DOCKER_IMAGE=$([[ "$SERVER_RUNTIME" == "docker" ]] && echo "$QDRANT_DOCKER_IMAGE" || true)
EOF

# Before the server starts: the search takes the whole machine.
if [[ "$RECALL" == "true" ]]; then
  compute_ground_truth 2>&1 | tee "$LOGS_DIR/recall.log"
fi

# --- 2. start Qdrant --------------------------------------------------------
if [[ "$SERVER_RUNTIME" == "docker" ]]; then
  log "Starting Qdrant container from $QDRANT_DOCKER_IMAGE"
  QDRANT_CONTAINER="vdb-bench-qdrant"
  # Drop a container left behind by an interrupted run.
  docker rm -f "$QDRANT_CONTAINER" >/dev/null 2>&1 || true
  docker run -d --name "$QDRANT_CONTAINER" \
    "${NUMA_DOCKER[@]}" \
    ${ULIMIT_DOCKER[@]+"${ULIMIT_DOCKER[@]}"} \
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
check_server_version qdrant "$QDRANT_VERSION" "$QDRANT_CONTAINER"

# --- 3. collection, index, load ---------------------------------------------
create_collection() {
  log "Creating Qdrant collection '$QDRANT_COLLECTION' from $COLLECTION_FILE"
  curl -fsS -X PUT -H 'Content-Type: application/json' \
    --data-binary "@$COLLECTION_FILE" \
    "$QDRANT_BASE_URL/collections/$QDRANT_COLLECTION" >/dev/null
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

wait_ready() {
  local one_segment=()
  if [[ "$USE_OPTIMIZERS_CONFIG" == "true" && "$DEFAULT_SEGMENT_NUMBER" == 1 ]]; then
    # Merging everything into one segment takes longer than the default timeout.
    one_segment=(--one-segment --telemetry-out "$LOGS_DIR/qdrant.telemetry.json" --interval 5 --timeout 14400)
  fi
  log "Waiting for the $QUANTIZATION collection to be ready"
  "$UTILS_BIN" wait-ready --backend qdrant --base-url "$QDRANT_BASE_URL" --collection "$QDRANT_COLLECTION" \
    ${one_segment[@]+"${one_segment[@]}"}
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
  save_collection_info qdrant "$QDRANT_BASE_URL" "$QDRANT_COLLECTION" "$out_dir/collection.json"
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
      stats_path="$k_dir/telemetry.jsonl"
    fi
    if [[ "$HWMON" == "true" ]]; then
      hw_path="$k_dir/hw.csv"
      hw_pid="$QDRANT_PID"
    fi
    log "Goose run: quantization=$QUANTIZATION k=$k ef_search=$ef queries=$QUERIES_FROM users=$users run_time=${RUN_TIME_SECONDS}s"
    BACKEND=qdrant \
    POOL_SOURCE=hdf5 \
    POOL_PATH="$HDF5" \
    POOL_SIZE=100000 \
    POOL_DATASET="$QUERIES_FROM" \
    SEARCH_LIMIT="$k" \
    OUTPUT_FORMAT=bin \
    HNSW_EF="$ef" \
    QDRANT_URL="$GRPC_URL" \
    QDRANT_COLLECTION="$QDRANT_COLLECTION" \
    USERS="$users" \
    RUN_TIME_SECONDS="$RUN_TIME_SECONDS" \
    WRITE_RPS="$write_rps" \
    WRITE_BATCH_SIZE="$write_batch_size" \
    WRITE_FIRST_ID="$NEXT_WRITE_ID" \
    STATS_URL="$QDRANT_BASE_URL/telemetry?details_level=4" \
    STATS_PATH="$stats_path" \
    HW_METRICS_PATH="$hw_path" \
    HW_SERVER_PID="$hw_pid" \
      "${NUMA_LOAD[@]}" "$BENCH_BIN" --host "$GRPC_URL" --hatch-rate "$users" \
      2>&1 | tee "$out_file" || true
    if [[ "$WRITES" == "true" ]]; then
      NEXT_WRITE_ID=$((NEXT_WRITE_ID + WRITE_IDS_PER_RUN))
      save_collection_info qdrant "$QDRANT_BASE_URL" "$QDRANT_COLLECTION" "$k_dir/collection.json"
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
wait_ready
if [[ "$RECALL" == "true" ]]; then
  measure_recall qdrant "$QDRANT_BASE_URL" "$QDRANT_COLLECTION"
fi
log "Cooldown ${COOLDOWN_SECONDS}s — letting CPU settle after index build"
sleep "$COOLDOWN_SECONDS"
run_goose_all_users

log "Qdrant bench complete. Results: $RUN_DIR/"
