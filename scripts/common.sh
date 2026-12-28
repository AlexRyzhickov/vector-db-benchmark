#!/usr/bin/env bash
# Helpers shared by bench_casper.sh and bench_qdrant.sh.
# Source this file, do not execute it directly.

set -euo pipefail

# --- logging ----------------------------------------------------------------
log() {
  local name="${SCENARIO:-${RUN_LABEL:-}}"
  if [[ -n "$name" ]]; then
    printf '\n>>> [%s] %s\n' "$name" "$*"
  else
    printf '\n>>> %s\n' "$*"
  fi
}

# Snapshot of the machine under test. Written once per bench run, next to
# run.env. Missing tools are noted and do not fail the run.
write_host_info() {
  local out="$1"
  {
    printf 'collected_at=%s\n\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date)"

    echo "=== uname ==="
    uname -a || true
    echo

    echo "=== lscpu ==="
    if command -v lscpu >/dev/null 2>&1; then
      lscpu || true
    else
      echo "lscpu: not installed"
    fi
    echo

    echo "=== memory ==="
    if [[ -r /proc/meminfo ]]; then
      grep -E '^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapTotal|SwapFree|AnonHugePages|HugePages_Total|Hugepagesize):' /proc/meminfo || true
    else
      echo "/proc/meminfo: not available"
    fi
    echo

    # Frequency policy: anything but `performance` makes results drift with
    # how fast cores ramp up. Counted per value, since cores can differ.
    echo "=== cpu governor ==="
    local cpufreq=/sys/devices/system/cpu/cpu0/cpufreq
    if [[ -r "$cpufreq/scaling_governor" ]]; then
      echo "driver: $(cat "$cpufreq/scaling_driver" 2>/dev/null || echo unknown)"
      echo "governors (cores per value):"
      cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor 2>/dev/null | sort | uniq -c || true
    else
      echo "cpufreq: not available (VM/container or no driver)"
    fi
    echo

    # Transparent Huge Pages: changes TLB misses on random HNSW access and
    # can add tail-latency spikes. The current mode is the one in [brackets].
    echo "=== transparent hugepages ==="
    local thp=/sys/kernel/mm/transparent_hugepage
    if [[ -r "$thp/enabled" ]]; then
      echo "enabled: $(cat "$thp/enabled")"
      echo "defrag:  $(cat "$thp/defrag" 2>/dev/null || echo unknown)"
    else
      echo "transparent_hugepage: not available"
    fi
    echo

    echo "=== numa ==="
    if command -v numactl >/dev/null 2>&1; then
      numactl --hardware || true
    else
      echo "numactl: not installed"
    fi
  } >"$out"
}

# What is collected once for all scenarios of a run, in <RUN_ID>/hardware ($1) by
# the first of them, before its server starts:
#   udevadm.txt           machine, board, BIOS and memory modules
#   memory_bandwidth.txt  populated memory slots and the bandwidth
# Neither fails the run, the reason is in the file instead.
write_machine_info() {
  local dir="$1"
  local dmi=/sys/devices/virtual/dmi/id
  local field modules="" slots="unknown"
  if [[ -e "$dir/memory_bandwidth.txt" ]]; then
    return 0
  fi
  mkdir -p "$dir"

  # The number of populated channels and their speed set the bandwidth. systemd
  # reads the modules from the tables of the BIOS at boot, so unlike dmidecode
  # this needs no root. Without serial numbers and asset tags: results are
  # committed.
  if command -v udevadm >/dev/null 2>&1; then
    modules="$(udevadm info --query=property --path="$dmi" 2>/dev/null | grep '^MEMORY_' | grep -vE 'SERIAL|ASSET_TAG' || true)"
  fi
  if [[ -n "$modules" ]]; then
    slots="$(grep -cE '^MEMORY_DEVICE_[0-9]+_SIZE=[1-9]' <<<"$modules" || true) populated of $(sed -n 's/^MEMORY_ARRAY_NUM_DEVICES=//p' <<<"$modules")"
  fi
  {
    for field in sys_vendor product_name board_vendor board_name bios_vendor bios_version bios_date; do
      echo "$field: $(cat "$dmi/$field" 2>/dev/null || echo unknown)"
    done
    echo
    echo "${modules:-memory modules: unknown, udevadm is missing or too old, or the BIOS does not list them}"
  } >"$dir/udevadm.txt"

  log "Measuring memory bandwidth: $dir/memory_bandwidth.txt"
  {
    printf 'collected_at=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "memory slots: $slots (udevadm.txt)"
    echo
    # It takes seconds. Whatever happens to it, the scenarios must go on.
    timeout -k 10 300 "$UTILS_BIN" membw 2>&1 || echo "WARNING: memory bandwidth is not measured"
  } | tee "$dir/memory_bandwidth.txt"
}

# --- directory hygiene ------------------------------------------------------
# Remove everything inside $dir except the file named $keep. Used to wipe
# server storage/logs from previous runs while preserving the executable.
clean_dir() {
  local dir="$1"
  local keep="$2"
  if [[ ! -d "$dir" ]]; then
    return 0
  fi
  find "$dir" -mindepth 1 -maxdepth 1 ! -name "$keep" -exec rm -rf {} +
}

# --- HTTP readiness ---------------------------------------------------------
# Poll $url until curl gets a successful response or $timeout seconds elapse.
wait_for_http() {
  local url="$1"
  local label="$2"
  local timeout="${3:-60}"
  local i
  for ((i = 0; i < timeout; i++)); do
    if curl -fsS "$url" >/dev/null 2>&1; then
      log "$label is up"
      return 0
    fi
    sleep 1
  done
  echo "ERROR: $label did not become reachable at $url within ${timeout}s" >&2
  return 1
}

# --- bench version ----------------------------------------------------------
# Print the version of the benchmark in directory $1, from the git tag. The
# release archive has no git history and carries the version as ./VERSION,
# written by `make package-linux-x86`.
bench_version() {
  local root="$1"
  if [[ -f "$root/VERSION" ]]; then
    cat "$root/VERSION"
  elif ! git -C "$root" describe --tags --always --dirty; then
    echo "WARNING: no VERSION file and no git history in $root, the bench version is unknown" >&2
    echo unknown
  fi
}

check_quantization() {
  if [[ "$1" != "f32" && "$1" != "i8" ]]; then
    echo "ERROR: QUANTIZATION must be 'f32' or 'i8', got '$1'" >&2
    return 1
  fi
}

check_queries_from() {
  if [[ "$1" != "train" && "$1" != "test" ]]; then
    echo "ERROR: QUERIES_FROM must be 'train' or 'test', got '$1'" >&2
    return 1
  fi
}

# Ids of the vectors written during the load, when WRITE_FIRST_ID and
# WRITE_IDS_PER_RUN are empty: above those of the dataset, and a range of its own
# for every load, so that each write adds a vector.
DEFAULT_WRITE_FIRST_ID=1000000000
DEFAULT_WRITE_IDS_PER_RUN=100000000

# check_writes WRITES WRITE_RPS WRITE_BATCH_SIZE WRITE_FIRST_ID WRITE_IDS_PER_RUN
check_writes() {
  if [[ "$1" != "true" && "$1" != "false" ]]; then
    echo "ERROR: WRITES must be 'true' or 'false', got '$1'" >&2
    return 1
  fi
  # Or the searches would be measured without the writes that were asked for.
  if [[ "$1" == "false" && -n "$2" && "$2" != "0" ]]; then
    echo "ERROR: WRITE_RPS=$2 does nothing with WRITES=false, add WRITES=true" >&2
    return 1
  fi
  if [[ "$1" == "false" && -n "$3" && "$3" != "0" ]]; then
    echo "ERROR: WRITE_BATCH_SIZE=$3 does nothing with WRITES=false, add WRITES=true" >&2
    return 1
  fi
  if [[ "$1" == "true" && -n "$2" ]] && ! [[ "$2" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: WRITE_RPS must be a positive number of requests per second, got '$2'" >&2
    return 1
  fi
  if [[ "$1" == "true" && -n "$3" ]] && ! [[ "$3" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: WRITE_BATCH_SIZE must be a positive number of vectors per request, got '$3'" >&2
    return 1
  fi
  if [[ "$1" == "false" && -n "$4" ]]; then
    echo "ERROR: WRITE_FIRST_ID=$4 does nothing with WRITES=false, add WRITES=true" >&2
    return 1
  fi
  if [[ "$1" == "false" && -n "$5" ]]; then
    echo "ERROR: WRITE_IDS_PER_RUN=$5 does nothing with WRITES=false, add WRITES=true" >&2
    return 1
  fi
  if [[ "$1" == "true" && -n "$4" ]] && ! [[ "$4" =~ ^(0|[1-9][0-9]*)$ ]]; then
    echo "ERROR: WRITE_FIRST_ID must be a non-negative id, got '$4'" >&2
    return 1
  fi
  if [[ "$1" == "true" && -n "$5" ]] && ! [[ "$5" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: WRITE_IDS_PER_RUN must be a positive number of ids, got '$5'" >&2
    return 1
  fi
}

# Check the list of USERS values.
check_users() {
  local users seen=" "
  if [[ $# -eq 0 ]]; then
    echo "ERROR: USERS is empty" >&2
    exit 1
  fi
  for users in "$@"; do
    if ! [[ "$users" =~ ^[1-9][0-9]*$ ]]; then
      echo "ERROR: USERS must be positive integers, got '$users'" >&2
      exit 1
    fi
    if [[ "$seen" == *" $users "* ]]; then
      echo "ERROR: USERS lists $users twice" >&2
      exit 1
    fi
    seen+="$users "
  done
}

# Check that nothing would be written over. `make` has checked RUN_ID itself, and
# its directory may hold the scenarios that ran before this one (RUN_STARTED).
check_run_dir() {
  local dir="$RUN_DIR"
  if [[ -z "${RUN_STARTED:-}" ]]; then
    dir="$RESULTS_DIR/$RUN_ID"
  fi
  if [[ -e "$dir" ]]; then
    echo "ERROR: $dir already exists; pick another RUN_ID" >&2
    exit 1
  fi
}

# --- server version ---------------------------------------------------------
# Results are filed under <engine>@<version>, so the server that has started
# must be that version. Both engines print "Version: <x.y.z>" at startup.
# $3 is the container name, empty when the server is a host process.
check_server_version() {
  local engine="$1"
  local expected="$2"
  local container="$3"
  local output actual re='Version: v?([^, [:space:]]+)'
  if [[ -n "$container" ]]; then
    output="$(docker logs "$container" 2>/dev/null || true)"
  else
    output="$(cat "$LOGS_DIR/$engine.stdout")"
  fi
  if ! [[ "$output" =~ $re ]]; then
    echo "WARNING: $engine did not print its version, results are filed under $engine@$expected" >&2
    return 0
  fi
  actual="${BASH_REMATCH[1]}"
  if [[ "$actual" != "$expected" ]]; then
    echo "ERROR: the $engine that started is $actual, expected $expected." >&2
    echo "  Pass its version to make, or download the expected one with make download-$engine" >&2
    exit 1
  fi
  log "$engine version: $actual"
}

# --- collection files -------------------------------------------------------
check_collection_file() {
  [[ -f "$1" ]] || { echo "ERROR: missing collection file $1 (dataset $DATASET)" >&2; exit 1; }
}

# --- collection info --------------------------------------------------------
# Save what the engine says about the collection the load test is about to run
# on. A failure is only a warning: the built index is still worth measuring.
# Needs $UTILS_BIN.
save_collection_info() {
  local backend="$1"
  local base_url="$2"
  local collection="$3"
  local out="$4"
  "$UTILS_BIN" info --backend "$backend" --base-url "$base_url" --collection "$collection" --out "$out" || \
    echo "WARNING: $out is not written" >&2
}

# --- recall -----------------------------------------------------------------
# Needs $HDF5, $DATASET, $GT_DIR and the GT_* of scenarios/<dataset>/dataset.mk.
RECALL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/recall" && pwd)"

check_ground_truth_settings() {
  if [[ -z "$GT_METRIC" || -z "$GT_NORMALIZATION" || -z "$GT_QUERIES" || -z "$GT_K" ]]; then
    echo "ERROR: no GT_METRIC, GT_NORMALIZATION, GT_QUERIES and GT_K, set them in scenarios/$DATASET/dataset.mk" >&2
    return 1
  fi
  if ! "$RECALL_DIR/.venv/bin/python" -c 'import h5py, numpy, requests'; then
    echo "ERROR: recall needs the Python packages of scripts/recall, run make recall-deps" >&2
    return 1
  fi
}

check_recall() {
  if [[ "$1" != "true" && "$1" != "false" ]]; then
    echo "ERROR: RECALL must be 'true' or 'false', got '$1'" >&2
    return 1
  fi
  if [[ "$1" == "false" ]]; then
    return 0
  fi
  check_ground_truth_settings
  local k
  for k in $SEARCH_LIMITS; do
    if ((k > GT_K)); then
      echo "ERROR: k=$k is above GT_K=$GT_K of scenarios/$DATASET/dataset.mk" >&2
      return 1
    fi
  done
}

# recall.py with what both steps share, which describes the ground truth.
RECALL_PIN=()
run_recall_py() {
  NO_PROXY=localhost,127.0.0.1 no_proxy=localhost,127.0.0.1 PYTHONUNBUFFERED=1 \
    ${RECALL_PIN[@]+"${RECALL_PIN[@]}"} "$RECALL_DIR/.venv/bin/python" "$RECALL_DIR/recall.py" \
    --dataset "$HDF5" \
    --metric "$GT_METRIC" \
    --normalization "$GT_NORMALIZATION" \
    --limit-queries "$GT_QUERIES" \
    --gt exact \
    --gt-cache "$GT_DIR/$DATASET/gt.npy" \
    "$@"
}

# The exact neighbours, computed only when $GT_DIR has none that fit.
compute_ground_truth() {
  log "Ground truth for recall: $GT_DIR/$DATASET"
  run_recall_py --k "$GT_K" --gt-only
}

# Recall of the index just built, at the k and ef_search of the load, a line per
# k into recall.jsonl. A failure is only a warning: the index is still worth
# measuring.
measure_recall() {
  log "Measuring recall on $GT_QUERIES queries"
  # The server is running now: keep off its NUMA node, as bench does.
  RECALL_PIN=(${NUMA_LOAD[@]+"${NUMA_LOAD[@]}"})
  run_recall_py --backend "$1" --base-url "$2" --collection "$3" \
    --k "${SEARCH_LIMITS// /,}" --ef-search "${EF_SEARCH// /,}" --ef-per-k \
    --timeout 300 --json-out "$RUN_DIR/recall.jsonl" --quiet 2>&1 | tee -a "$LOGS_DIR/recall.log" || \
    echo "WARNING: recall is not measured for every k, see $LOGS_DIR/recall.log" >&2
}

# --- NUMA pinning -----------------------------------------------------------
# Echo a `numactl --cpunodebind=N --membind=N` prefix when $1 (node id) is set
# and `numactl` is available, otherwise echo nothing. Callers consume it as an
# array, so the empty case naturally degrades to "no prefix".
#
# Usage:
#   read -ra NUMA_SERVER < <(numa_prefix "${SERVER_NUMA_NODE:-}")
#   "${NUMA_SERVER[@]}" ./casper ...
numa_prefix() {
  local node="$1"
  if [[ -z "$node" ]]; then
    echo
    return 0
  fi
  if ! command -v numactl >/dev/null 2>&1; then
    echo "WARNING: numactl not installed, ignoring NUMA pinning for node=$node" >&2
    echo
    return 0
  fi
  printf 'numactl --cpunodebind=%s --membind=%s\n' "$node" "$node"
}

# --- server runtime ---------------------------------------------------------
# SERVER_RUNTIME picks how the server under test is started:
#   binary — the downloaded executable on the host (default)
#   docker — the official image; storage lives in the container and goes away
#            with it, so there is nothing to wipe between runs.
# import/bench always run as host binaries.
check_server_runtime() {
  case "$1" in
    binary|docker) ;;
    *)
      echo "ERROR: SERVER_RUNTIME must be 'binary' or 'docker', got '$1'" >&2
      return 1
      ;;
  esac
  if [[ "$1" == "docker" ]] && ! command -v docker >/dev/null 2>&1; then
    echo "ERROR: SERVER_RUNTIME=docker but 'docker' is not installed" >&2
    return 1
  fi
}

# Docker counterpart of numa_prefix: echo `--cpuset-cpus=<node cpus>
# --cpuset-mems=N` when $1 is set, otherwise nothing. numactl in front of
# `docker run` would pin only the client, not the container.
numa_docker_args() {
  local node="$1"
  if [[ -z "$node" ]]; then
    echo
    return 0
  fi
  local cpulist="/sys/devices/system/node/node${node}/cpulist"
  if [[ ! -r "$cpulist" ]]; then
    echo "WARNING: $cpulist not found, ignoring NUMA pinning for node=$node" >&2
    echo
    return 0
  fi
  printf -- '--cpuset-cpus=%s --cpuset-mems=%s\n' "$(<"$cpulist")" "$node"
}

check_hwmon() {
  if [[ "$1" != "true" && "$1" != "false" ]]; then
    echo "ERROR: HWMON must be 'true' or 'false', got '$1'" >&2
    return 1
  fi
}

# apply_ulimit SET_ULIMIT ULIMIT
# With true set the limit of open files (ulimit -n) of this script and of all it
# starts, the server too. A container does not inherit it: ULIMIT_DOCKER has the
# `docker run` arguments for that.
ULIMIT_DOCKER=()
apply_ulimit() {
  if [[ "$1" != "true" && "$1" != "false" ]]; then
    echo "ERROR: SET_ULIMIT must be 'true' or 'false', got '$1'" >&2
    return 1
  fi
  if [[ "$1" == "false" ]]; then
    if [[ -n "$2" ]]; then
      echo "ERROR: ULIMIT=$2 does nothing with SET_ULIMIT=false, add SET_ULIMIT=true" >&2
      return 1
    fi
    return 0
  fi
  if ! [[ "$2" =~ ^[1-9][0-9]*$ ]]; then
    echo "ERROR: SET_ULIMIT=true needs ULIMIT, a positive number of open files, got '$2'" >&2
    return 1
  fi
  local before
  before="$(ulimit -Sn)"
  if ! ulimit -n "$2"; then
    echo "ERROR: cannot set the limit of open files to $2, the hard limit is $(ulimit -Hn)" >&2
    return 1
  fi
  ULIMIT_DOCKER=(--ulimit "nofile=$2:$2")
  log "Limit of open files: $before -> $(ulimit -Sn)"
}

# Stop container $1, save its output to $2.stdout / $2.stderr and remove it.
# Safe to call when the name is empty or the container is gone.
stop_container() {
  local name="${1:-}"
  local logs_prefix="$2"
  if [[ -z "$name" ]] || ! docker inspect "$name" >/dev/null 2>&1; then
    return 0
  fi
  log "Stopping container $name…"
  docker stop -t 30 "$name" >/dev/null 2>&1 || true
  docker logs "$name" >"$logs_prefix.stdout" 2>"$logs_prefix.stderr" || true
  docker rm -f "$name" >/dev/null 2>&1 || true
}

# --- process control --------------------------------------------------------
# Send SIGTERM to a PID and wait until it actually exits (max 30s),
# then SIGKILL if still alive. Safe to call when pid is empty / dead.
stop_pid() {
  local pid="${1:-}"
  if [[ -z "$pid" ]] || ! kill -0 "$pid" 2>/dev/null; then
    return 0
  fi
  log "Stopping pid=$pid (SIGTERM)…"
  kill -TERM "$pid" 2>/dev/null || true
  local i
  for ((i = 0; i < 30; i++)); do
    if ! kill -0 "$pid" 2>/dev/null; then
      log "pid=$pid exited"
      return 0
    fi
    sleep 1
  done
  log "pid=$pid still alive after 30s, sending SIGKILL"
  kill -KILL "$pid" 2>/dev/null || true
}
