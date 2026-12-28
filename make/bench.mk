# Bench: end-to-end Casper / Qdrant runs (see scripts/bench_*.sh).
#
# All artifacts (server logs, bench results) end up under $(RESULTS_DIR).
# Server storage directories are wiped before each bench so runs are
# independent.

RESULTS_DIR ?= $(HERE)/results

# Casper license token.
LICENSE_TOKEN ?= eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJleHAiOjE4MjU1ODE2NzIsImZyZWUiOnRydWV9.1RW9Q3JyAtc_DiwtAnZA0gfRYWfHTIRusQ57XR3TV_U

# Load knobs (forwarded to the bench binary via env).
# USERS may be a list ("32 64 128"): the data is loaded and the index built once,
# then every number of users is measured on it.
USERS ?= 32
# f32 or i8. One run builds one collection.
QUANTIZATION ?= f32
RUN_TIME_SECONDS ?= 90
SEARCH_LIMITS ?= 10 100 1000 10000 100000
EF_SEARCH ?= 10 100 1000 10000 100000
# Split of the HDF5 file the queries are taken from: train (vectors that are in the
# index) or test (vectors that are not).
QUERIES_FROM ?= train

# Recall of the index, measured before the load: true | false. The ground truth
# is of the dataset, see dataset.mk.
RECALL ?= false
# Write new vectors during the load: true | false; how many requests a second, 100
# when empty, and how many vectors in each, 1 when empty. Their ids start at
# WRITE_FIRST_ID, 1000000000 when empty, and every next load (each k of each USERS) starts
# WRITE_IDS_PER_RUN ids further, 100000000 when empty. Any of them without
# WRITES=true is an error.
WRITES ?= false
WRITE_RPS ?=
WRITE_BATCH_SIZE ?=
WRITE_FIRST_ID ?=
WRITE_IDS_PER_RUN ?=

# Qdrant collection optimizers config knobs.
QDRANT_USE_OPTIMIZERS_CONFIG ?= false
QDRANT_DEFAULT_SEGMENT_NUMBER ?= 1

# Optional NUMA pinning for multi-socket boxes. Empty = no pinning. Example
# for a 2-socket EPYC: SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 (server on
# socket 1, bench+import on socket 0 so the generator doesn't steal CPU
# from the server under test).
SERVER_NUMA_NODE ?=
LOAD_NUMA_NODE ?=

# Results go to $(RESULTS_DIR)/<RUN_ID>/<dataset>/<engine>@<version>/
# [<SCENARIO>/]: logs/ of the server and users-<n>/k=<k>/ of the bench. RUN_ID is the
# UTC start time of this `make` invocation; it is exported so every nested
# $(MAKE) of a scenario writes under the same RUN_ID. SCENARIO is set by the
# scenarios to their name; bench-casper / bench-qdrant have no such directory.
# RUN_LABEL is an optional note, kept in run.env.
ifndef RUN_ID
RUN_ID := $(shell date -u +%Y%m%dT%H%M%SZ)
endif
export RUN_ID
# Set for everything this `make` starts: only the first one checks that RUN_ID is
# new, the scenarios after it write to the same directory.
RUN_ID_CHECK := $(if $(RUN_STARTED),,true)
export RUN_STARTED := true
SCENARIO ?=
RUN_LABEL ?=

# How the server under test is started: binary (downloaded executable on the
# host) or docker (official image; storage stays inside the container).
# import/bench/utils always run as host binaries.
SERVER_RUNTIME ?= binary
CASPER_DOCKER_IMAGE ?= alexryzhickov/casper:$(CASPER_VERSION)
QDRANT_DOCKER_IMAGE ?= qdrant/qdrant:$(QDRANT_VERSION)

# Hardware sampler in bench (k=<k>/hw.csv): true | false. Always off with
# SERVER_RUNTIME=docker.
HWMON ?= true

# Limit of open files (ulimit -n) of the server and the bench: false keeps that of
# the shell, true sets it to ULIMIT, which is then required.
SET_ULIMIT ?= false
ULIMIT ?=

# The Python environment of recall.py is needed only with RECALL=true.
RECALL_DEP := $(if $(filter true,$(RECALL)),$(RECALL_PYTHON))

# The server binary is a prerequisite only when it is what we run.
CASPER_SERVER_DEP := $(if $(filter docker,$(SERVER_RUNTIME)),,$(CASPER_BIN))
QDRANT_SERVER_DEP := $(if $(filter docker,$(SERVER_RUNTIME)),,$(QDRANT_BIN))

.PHONY: check-run-id bench-casper bench-qdrant clean-storage clean-results

check-run-id:
	@if [ -n "$(RUN_ID_CHECK)" ] && [ -e "$(RESULTS_DIR)/$(RUN_ID)" ]; then \
		echo "ERROR: $(RESULTS_DIR)/$(RUN_ID) already exists; pick another RUN_ID" >&2; exit 1; \
	fi

bench-casper: check-run-id $(CASPER_SERVER_DEP) $(IMPORT_BIN) $(BENCH_BIN) $(UTILS_BIN) $(RECALL_DEP)
	@HDF5=$(HDF5) RESULTS_DIR=$(RESULTS_DIR) LICENSE_TOKEN=$(LICENSE_TOKEN) \
	 QUANTIZATION="$(QUANTIZATION)" \
	 USERS="$(USERS)" RUN_TIME_SECONDS=$(RUN_TIME_SECONDS) \
	 SEARCH_LIMITS="$(SEARCH_LIMITS)" \
	 EF_SEARCH="$(EF_SEARCH)" \
	 QUERIES_FROM="$(QUERIES_FROM)" \
	 RECALL="$(RECALL)" $(GT_ENV) \
	 WRITES="$(WRITES)" WRITE_RPS="$(WRITE_RPS)" WRITE_BATCH_SIZE="$(WRITE_BATCH_SIZE)" \
	 WRITE_FIRST_ID="$(WRITE_FIRST_ID)" WRITE_IDS_PER_RUN="$(WRITE_IDS_PER_RUN)" \
	 SERVER_NUMA_NODE="$(SERVER_NUMA_NODE)" \
	 LOAD_NUMA_NODE="$(LOAD_NUMA_NODE)" \
	 RUN_ID="$(RUN_ID)" \
	 SCENARIO="$(SCENARIO)" \
	 RUN_LABEL="$(RUN_LABEL)" \
	 SERVER_RUNTIME="$(SERVER_RUNTIME)" \
	 HWMON="$(HWMON)" \
	 SET_ULIMIT="$(SET_ULIMIT)" ULIMIT="$(ULIMIT)" \
	 CASPER_VERSION="$(CASPER_VERSION)" \
	 CASPER_DOCKER_IMAGE="$(CASPER_DOCKER_IMAGE)" \
	 ./scripts/bench_casper.sh

bench-qdrant: check-run-id $(QDRANT_SERVER_DEP) $(IMPORT_BIN) $(BENCH_BIN) $(UTILS_BIN) $(RECALL_DEP)
	@HDF5=$(HDF5) RESULTS_DIR=$(RESULTS_DIR) \
	 QUANTIZATION="$(QUANTIZATION)" \
	 USERS="$(USERS)" RUN_TIME_SECONDS=$(RUN_TIME_SECONDS) \
	 SEARCH_LIMITS="$(SEARCH_LIMITS)" \
	 EF_SEARCH="$(EF_SEARCH)" \
	 QUERIES_FROM="$(QUERIES_FROM)" \
	 RECALL="$(RECALL)" $(GT_ENV) \
	 WRITES="$(WRITES)" WRITE_RPS="$(WRITE_RPS)" WRITE_BATCH_SIZE="$(WRITE_BATCH_SIZE)" \
	 WRITE_FIRST_ID="$(WRITE_FIRST_ID)" WRITE_IDS_PER_RUN="$(WRITE_IDS_PER_RUN)" \
	 SERVER_NUMA_NODE="$(SERVER_NUMA_NODE)" \
	 LOAD_NUMA_NODE="$(LOAD_NUMA_NODE)" \
	 RUN_ID="$(RUN_ID)" \
	 SCENARIO="$(SCENARIO)" \
	 RUN_LABEL="$(RUN_LABEL)" \
	 SERVER_RUNTIME="$(SERVER_RUNTIME)" \
	 HWMON="$(HWMON)" \
	 SET_ULIMIT="$(SET_ULIMIT)" ULIMIT="$(ULIMIT)" \
	 QDRANT_VERSION="$(QDRANT_VERSION)" \
	 QDRANT_DOCKER_IMAGE="$(QDRANT_DOCKER_IMAGE)" \
	 QDRANT_USE_OPTIMIZERS_CONFIG="$(QDRANT_USE_OPTIMIZERS_CONFIG)" \
	 QDRANT_DEFAULT_SEGMENT_NUMBER="$(QDRANT_DEFAULT_SEGMENT_NUMBER)" \
	 ./scripts/bench_qdrant.sh

clean-storage:
	rm -rf ./casper/storage ./qdrant/storage ./qdrant/snapshots

clean-results:
	rm -rf $(RESULTS_DIR)
