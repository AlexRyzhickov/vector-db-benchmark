# Vector DB Benchmark

This repository is a high-load benchmark harness for Casper and Qdrant. Compared versions: Casper `v0.2.0` vs Qdrant `v1.20.2`. The load-testing layer in this project is built on top of the [Goose](https://github.com/tag1consulting/goose) library.

All logs and benchmark outputs are saved under `results/<RUN_ID>/<engine>/[<RUN_LABEL>/]`: `RUN_ID` is the UTC start time of the `make` invocation (a whole scenario shares it), `RUN_LABEL` is optional. Earlier runs are never overwritten. Each `bench` run also writes a hardware trace `k=<k>.hw.csv` next to the log: per-core CPU, system RAM/swap, and the server process RSS, sampled once per second so RPS can be aligned with host load. The same sampler is available on its own as `./bench/hwmon`. Turn the trace off with `HWMON=false`; it is always off with `SERVER_RUNTIME=docker`.

## Download and Extract

1) Download the release archive:

```bash
wget https://github.com/AlexRyzhickov/vector-db-benchmark/releases/download/v0.1.3/vector-db-benchmark-unknown-linux-gnu.tar.gz
```

2) Extract:

```bash
tar -xzf vector-db-benchmark-unknown-linux-gnu.tar.gz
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

By default the server runs from the downloaded binary (`SERVER_RUNTIME=binary`). With `SERVER_RUNTIME=docker` it runs from the official image instead (`CASPER_DOCKER_IMAGE`, `QDRANT_DOCKER_IMAGE`); its storage lives inside the container and is removed with it. `import` and `bench` still run on the host. NUMA pinning maps to `--cpuset-cpus`/`--cpuset-mems`. The hardware trace (`k=<k>.hw.csv`) is not written in this mode.

```bash
make bench-casper SERVER_RUNTIME=docker RUN_LABEL=docker-check
make qdrant-scenario SERVER_RUNTIME=docker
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

### Overrides Example

- `HDF5` — path to the input dataset file used for import and query pool generation.
- `USERS` — number of concurrent Goose virtual users (load level).
- `RUN_TIME_SECONDS` — duration of each benchmark run in seconds.
- `SEARCH_LIMITS` — list of `k` values (`top-k`) to benchmark sequentially.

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

Binaries are not stored in git. When running from a git clone, `make bench-*` downloads the Casper/Qdrant release binaries and cross-compiles `import`/`bench` for `x86_64-unknown-linux-gnu` on first use. To refresh them (e.g. after changing `CASPER_VERSION`/`QDRANT_VERSION` or the Rust sources), run `make download-binaries` / `make build-tools-linux-x86`. `make package-linux-x86` builds the release archive and works on any host, including macOS.
- Optional: `numactl` (for NUMA pinning)
- Dataset file (default): `deep-image-96-angular.hdf5` in this directory
