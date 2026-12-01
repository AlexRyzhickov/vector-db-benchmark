# Bench: end-to-end Casper / Qdrant runs (see scripts/bench_*.sh).
#
# All artifacts (server logs, bench results) end up under $(RESULTS_DIR).
# Server storage directories are wiped before each bench so runs are
# independent.

HDF5 ?= $(HERE)/deep-image-96-angular.hdf5
RESULTS_DIR ?= $(HERE)/results

# Casper license token.
LICENSE_TOKEN ?= eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJleHAiOjE4MjU1ODE2NzIsImZyZWUiOnRydWV9.1RW9Q3JyAtc_DiwtAnZA0gfRYWfHTIRusQ57XR3TV_U

# Load knobs (forwarded to the bench binary via env).
USERS ?= 32
RUN_TIME_SECONDS ?= 90
SEARCH_LIMITS ?= 10 100 1000 10000 100000
EF_SEARCH ?= 10 100 1000 10000 100000

# Qdrant collection optimizers config knobs.
QDRANT_USE_OPTIMIZERS_CONFIG ?= false
QDRANT_DEFAULT_SEGMENT_NUMBER ?= 1

# Optional NUMA pinning for multi-socket boxes. Empty = no pinning. Example
# for a 2-socket EPYC: SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 (server on
# socket 1, bench+import on socket 0 so the generator doesn't steal CPU
# from the server under test).
SERVER_NUMA_NODE ?=
LOAD_NUMA_NODE ?=

# Results subdirectory under results/<engine>/. Required for bench-casper and bench-qdrant.
RUN_LABEL ?=

.PHONY: bench-casper bench-qdrant clean-storage clean-results

bench-casper: $(CASPER_BIN) $(IMPORT_BIN) $(BENCH_BIN)
	@HDF5=$(HDF5) RESULTS_DIR=$(RESULTS_DIR) LICENSE_TOKEN=$(LICENSE_TOKEN) \
	 USERS=$(USERS) RUN_TIME_SECONDS=$(RUN_TIME_SECONDS) \
	 SEARCH_LIMITS="$(SEARCH_LIMITS)" \
	 EF_SEARCH="$(EF_SEARCH)" \
	 SERVER_NUMA_NODE="$(SERVER_NUMA_NODE)" \
	 LOAD_NUMA_NODE="$(LOAD_NUMA_NODE)" \
	 RUN_LABEL="$(RUN_LABEL)" \
	 ./scripts/bench_casper.sh

bench-qdrant: $(QDRANT_BIN) $(IMPORT_BIN) $(BENCH_BIN)
	@HDF5=$(HDF5) RESULTS_DIR=$(RESULTS_DIR) \
	 USERS=$(USERS) RUN_TIME_SECONDS=$(RUN_TIME_SECONDS) \
	 SEARCH_LIMITS="$(SEARCH_LIMITS)" \
	 EF_SEARCH="$(EF_SEARCH)" \
	 SERVER_NUMA_NODE="$(SERVER_NUMA_NODE)" \
	 LOAD_NUMA_NODE="$(LOAD_NUMA_NODE)" \
	 RUN_LABEL="$(RUN_LABEL)" \
	 QDRANT_USE_OPTIMIZERS_CONFIG="$(QDRANT_USE_OPTIMIZERS_CONFIG)" \
	 QDRANT_DEFAULT_SEGMENT_NUMBER="$(QDRANT_DEFAULT_SEGMENT_NUMBER)" \
	 ./scripts/bench_qdrant.sh

clean-storage:
	rm -rf ./casper/storage ./qdrant/storage ./qdrant/snapshots

clean-results:
	rm -rf $(RESULTS_DIR)
