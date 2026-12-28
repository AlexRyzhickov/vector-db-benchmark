# Vector DB Benchmark

This repository is a high-load benchmark harness for Casper and Qdrant. Compared versions: Casper `v0.2.1` vs Qdrant `v1.20.2`. The load-testing layer in this project is built on top of the [Goose](https://github.com/tag1consulting/goose) library.

Everything one run writes, the server logs and the benchmark outputs, is in one directory: `results/<RUN_ID>/<dataset>/<engine>@<version>/<scenario>/` for `make scenario <name>`, and `results/<RUN_ID>/<dataset>/<engine>@<version>/` itself for `make bench-casper` / `make bench-qdrant`. Inside it is the same:

```text
├── run.env, hardware.txt, bench_version.txt   # settings, machine, version of the benchmark
├── create_collection.json
├── recall.jsonl                               # RECALL=true
├── logs/                                      # server, import, recall
└── users-<n>/
    ├── collection.json                        # the collection before the load
    └── k=<k>/
        ├── bench.log
        ├── hw.csv
        ├── collection.json                    # WRITES=true: the collection after the load
        └── collection.jsonl | telemetry.jsonl # WRITES=true: Casper | Qdrant during the load
```

The first scenario of a run also writes two files for all of them into `results/<RUN_ID>/hardware/`, before its server starts:

- `udevadm.txt` — machine, board, BIOS and memory modules (slot, size, speed), from `udevadm` and `/sys`, without serial numbers and asset tags. Root is not needed.
- `memory_bandwidth.txt` — how many memory slots are populated, and the memory bandwidth of every NUMA node and of all of them at once: `read` (a sum of an array) and `triad` (as in STREAM). The same test is available on its own as `./bin/utils membw`.

When one of them cannot be collected, the file says why and the run goes on.

`RUN_ID` is the UTC start time of the `make` invocation (all its scenarios share it). It can be set, `RUN_ID=<name>`; when `results/<RUN_ID>/` already exists, `make` refuses to start, so earlier runs are never overwritten. `RUN_LABEL` is an optional note, kept in `run.env`. Each `bench` run also writes a hardware trace `k=<k>/hw.csv` next to the log: per-core CPU, system RAM/swap, and the server process RSS, sampled once per second so RPS can be aligned with host load. The same sampler is available on its own as `./bin/hwmon`. Turn the trace off with `HWMON=false`; it is always off with `SERVER_RUNTIME=docker`.

## Download and Extract

1) Download the release archive:

```bash
wget https://github.com/AlexRyzhickov/vector-db-benchmark/releases/download/v0.4.0/vector-db-benchmark-x86_64-unknown-linux-gnu.tar.gz
```

2) Extract:

```bash
tar -xzf vector-db-benchmark-x86_64-unknown-linux-gnu.tar.gz
```

3) Go to the project directory:

```bash
cd vector-db-benchmark
```

4) Download dataset:

```bash
# Alternative: make download-dataset-deep-image-96-angular.hdf5

wget http://ann-benchmarks.com/deep-image-96-angular.hdf5
```


## Run Benchmarks

Casper:

```bash
make bench-casper
```

Qdrant:

```bash
make bench-qdrant
```

One run builds one index: f32 by default, `QUANTIZATION=i8` for int8.

## Run Benchmarks with Advanced Parameters

### NUMA Pinning

Casper:

```bash
make bench-casper SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0
```

Qdrant:

```bash
make bench-qdrant SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0
```

### Server in Docker

By default the server runs from the downloaded binary (`SERVER_RUNTIME=binary`). With `SERVER_RUNTIME=docker` it runs from the official image instead (`CASPER_DOCKER_IMAGE`, `QDRANT_DOCKER_IMAGE`); its storage lives inside the container and is removed with it. `import` and `bench` still run on the host. NUMA pinning maps to `--cpuset-cpus`/`--cpuset-mems`. The hardware trace (`k=<k>/hw.csv`) is not written in this mode.

```bash
make bench-casper SERVER_RUNTIME=docker RUN_LABEL=docker-check
make bench-qdrant SERVER_RUNTIME=docker RUN_LABEL=docker-check
```

### Concurrency Examples

Casper (higher concurrency):

```bash
make bench-casper USERS=64
```

Qdrant (higher concurrency):

```bash
make bench-qdrant USERS=64
```

Casper (higher concurrency + NUMA pinning):

```bash
make bench-casper USERS=64 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0
```

Qdrant (higher concurrency + NUMA pinning):

```bash
make bench-qdrant USERS=64 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0
```

### Scenarios and Collection Settings

Everything tied to a dataset is in `scenarios/<dataset>/`: `dataset.mk` says where it is downloaded from and how its ground truth for recall is built, and in `<engine>/` `scenario.mk` holds the scenarios with all their settings, and the JSON files are the create collection requests, sent to the engine as they are. `<dataset>` is the name of the HDF5 file, `deep-image-96-angular.hdf5` by default. To run on another dataset, add its directory and pass `DATASET=<file name>` (or `HDF5=<path>`). The default Qdrant files are `f32.json` and `i8.json`; with `QDRANT_USE_OPTIMIZERS_CONFIG=true` the bench takes `<f32|i8>-segments-<QDRANT_DEFAULT_SEGMENT_NUMBER>.json`. Each run keeps a copy as `create_collection.json`.

A scenario is one server run with one index. It runs exactly as written in `scenario.mk`: passing a setting on the command line or through the environment is an error. For a one-off run with other settings use `make bench-casper` / `make bench-qdrant`.

```bash
make scenario qdrant-f32-segments-1   # one: qdrant-<f32|i8>[-numa][-segments-1], casper-<f32|i8>[-numa], any of them with -write-100
make qdrant-scenario                  # the base set of Qdrant, one after another
make casper-scenario                  # the base set of Casper
make all-base-scenarios               # the base sets: Casper, then Qdrant
make qdrant-scenario-with-parallel-writing   # Qdrant with writes during the load
make casper-scenario-with-parallel-writing   # Casper with writes during the load
make all-scenarios-with-parallel-writing     # both, Casper first
make all-scenarios                    # everything: the base sets, then the ones with writes
make scenario                         # list the names
```

### Recall

With `RECALL=true` the bench also measures recall: the share of the exact `k` nearest neighbours that a search returns. It is measured once per index, after the build and before the load, at the same `k` and `ef_search` pairs as the load.

```bash
make bench-casper RECALL=true
```

It is measured by `scripts/recall/recall.py`. Its packages are in `scripts/recall/pyproject.toml` and are installed with [Poetry](https://python-poetry.org/docs/#installation) into `scripts/recall/.venv` on the first run with `RECALL=true`, or ahead of time:

```bash
make recall-deps
```

- How the ground truth is built is a property of the dataset, in `scenarios/<dataset>/dataset.mk`: `GT_QUERIES` first vectors of `test` (they are not in the index, whatever `QUERIES_FROM` is), `GT_K` nearest neighbours of each, `GT_METRIC` and `GT_NORMALIZATION`. They are checked against the index before recall is measured. A `k` above `GT_K` is an error.
- It is computed once, before the server starts or ahead of time by `make gt`, and kept in `GT_DIR` (`./gt/<dataset>/`) for every later run of either engine. 1000 queries at `k=100000` take 400 MB. The vectors of `train` are not checked for changes: after replacing them under the same file name, delete that directory.
- Results: `recall.jsonl`, a line per `k`, in the directory of the scenario, the output in `logs/recall.log`.

In a scenario `RECALL` is set in `scenario.mk`, like everything else.

### Writes During the Load

With `WRITES=true` the bench sends `WRITE_RPS` requests every second (100 by default) of `WRITE_BATCH_SIZE` new vectors each (1 by default) while it searches, e.g. `WRITE_RPS=20 WRITE_BATCH_SIZE=5` is 100 vectors a second; either without `WRITES=true` is an error. The rate does not depend on how fast the server answers. Every scenario of the base set has a twin with `-write-100` at the end of its name, the same but for the writes; so are its results, e.g. `qdrant-f32-segments-1-write-100/` to be compared with `qdrant-f32-segments-1/`. The vectors are those of the query pool with noise added, under ids from `WRITE_FIRST_ID` (1000000000 by default); every load (each k of each `USERS`) takes `WRITE_IDS_PER_RUN` ids of its own (100000000 by default), so that each write adds a vector. A load must not write more than that, `WRITE_RPS × WRITE_BATCH_SIZE × RUN_TIME_SECONDS`, or it overwrites the vectors of the next one. Either without `WRITES=true` is an error.

Every `k=<k>/bench.log` then ends with:

```text
Writes: ok=<requests> failed=<requests> (<%>) seconds=<s> RPS=<requests/s> batch=<n> vectors=<n> vectors/s=<rate>
Write latency (us): mean p50 p95 p99 p99.9 max
Vectors: before=<n> after=<n> added=<n> written=<n> OK
Index lag: <n> vectors at the end of the load, caught up in <s>s
```

- `Vectors` is what the server holds before and after the load. `MISMATCH` instead of `OK` means that it has not grown by the vectors of the successful requests.
- `Index lag` is how many acknowledged vectors a search could not find yet when the load ended. The next load starts once there are none, or after 120 seconds.
- A write is acknowledged by both engines before it is in the index (`wait=false` for Qdrant).
- `k=<k>/collection.jsonl` (Casper, `GET /collections/<name>`) and `k=<k>/telemetry.jsonl` (Qdrant, `GET /telemetry?details_level=4`) are what the engine says during the load: a line at the start, every 5 seconds and at the end, with the time of the request (`unix_ms`, as in `k=<k>/hw.csv`), how long it took (`took_ms`) and the whole `answer`, or the `error`.
- `k=<k>/collection.json` is what the engine says about the collection after that load.
- The collection grows from one load to the next. Recall is measured before the first of them.
- Casper is created from `<f32|i8>-write.json`, where `max_size` leaves room for the new vectors.

### Overrides Example

- `HDF5` — path to the input dataset file used for import and query pool generation.
- `USERS` — number of concurrent Goose virtual users (load level). Can be a list, `USERS="32 64 128"`: the data is loaded and the index built once, then every value is measured on it.
- `QUANTIZATION` — `f32` (default) or `i8`.
- `RUN_TIME_SECONDS` — duration of each benchmark run in seconds.
- `SEARCH_LIMITS` — list of `k` values (`top-k`) to benchmark sequentially.
- `QUERIES_FROM` — split of the HDF5 file the queries are taken from: `train` (default, the vectors that are in the index) or `test` (vectors that are not). `train` is always what is imported.
- `RECALL` — `true` measures recall of the index before the load, `false` (default) does not. See [Recall](#recall).
- `SET_ULIMIT` — `true` sets the limit of open files (`ulimit -n`) of the server and the bench to `ULIMIT`, `false` (default) keeps that of the shell. The scenarios with writes set it to 65535: with a low limit Qdrant fails with `Too many open files` and the collection turns `red`. When the limit cannot be set, the run does not start.
- `ULIMIT` — that limit, e.g. `65535`. Required with `SET_ULIMIT=true`, an error without it.

```bash
make bench-casper \
  HDF5=./deep-image-96-angular.hdf5 \
  USERS=32 \
  RUN_TIME_SECONDS=90 \
  SEARCH_LIMITS="10 100 1000 10000 100000"
```

## Prerequisites

- Bash, `curl`, `make`
- Rust toolchain via rustup, Docker and [`cross`](https://github.com/cross-rs/cross) — when running from a git clone; not needed with the release archive

Binaries are not stored in git. When running from a git clone, `make bench-*` downloads the Casper/Qdrant release binaries and cross-compiles `import`/`bench`/`utils` for `x86_64-unknown-linux-gnu` on first use. To refresh them (e.g. after changing `CASPER_VERSION`/`QDRANT_VERSION` or the Rust sources), run `make download-binaries` / `make build-tools-linux-x86`. `make package-linux-x86` builds the release archive and works on any host, including macOS.
- Optional: `numactl` (for NUMA pinning)
- Optional: Python 3.10+ and Poetry (for `RECALL=true`)
- Dataset file (default): `deep-image-96-angular.hdf5` in this directory
