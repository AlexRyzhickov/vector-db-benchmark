# Performance bench harness. Two end-to-end commands:
#   make bench-casper  — clean ./casper/, start it, load HDF5, build one index
#                        (QUANTIZATION=f32 or i8), run bench, save results.
#   make bench-qdrant  — same flow for Qdrant.
#
# Targets are split by area under ./make/:
#   dataset.mk        — the dataset and its ground truth (gt)
#   dev.mk            — download server binaries, build helper tools, dataset
#   bench.mk          — bench-casper / bench-qdrant / clean-* and their knobs
#   release.mk        — package-linux-x86 (release archive)
#   scenarios.mk      — scenario <name>; the scenarios themselves are in
#                       ./scenarios/<dataset>/<engine>/

HERE := $(CURDIR)

# Compared vector DB versions in this benchmark (override on demand).
CASPER_VERSION ?= v0.2.1
QDRANT_VERSION ?= v1.20.2

.DEFAULT_GOAL := help

include make/dataset.mk make/dev.mk make/bench.mk make/release.mk make/scenarios.mk

.PHONY: help

help:
	@echo "Targets:"
	@echo "  build-tools-linux-x86 — cross-compile ./crates (import, bench, hwmon, utils) into ./bin for x86_64 Linux (needs Docker + cross)"
	@echo "  download-dataset-deep-image-96-angular.hdf5 — download deep-image-96-angular.hdf5"
	@echo "  download-casper — download/update ./casper/casper binary"
	@echo "  download-qdrant — download/update ./qdrant/qdrant binary"
	@echo "  download-binaries — download/update both server binaries"
	@echo "  gt             — compute the ground truth of the dataset, unless it is there (done on the first RECALL=true)"
	@echo "  recall-deps    — install the Python packages of scripts/recall with Poetry (done on the first RECALL=true)"
	@echo "  package-linux-x86 — build tools + binaries and create the x86_64-unknown-linux-gnu archive"
	@echo "  bench-casper   — full end-to-end bench against Casper, one index (QUANTIZATION)"
	@echo "  bench-qdrant   — full end-to-end bench against Qdrant, one index (QUANTIZATION)"
	@echo "  clean-storage  — remove ./casper/storage, ./qdrant/storage, ./qdrant/snapshots"
	@echo "  clean-results  — remove $(RESULTS_DIR) (bench logs and result files)"
	@echo "  scenario <name> — run a scenario exactly as written in scenarios/<dataset>/; names:"
	@echo "      $(CASPER_SCENARIOS)"
	@echo "      $(QDRANT_SCENARIOS)"
	@echo "      $(SCENARIOS_WITH_PARALLEL_WRITING)"
	@echo "  casper-scenario — the base set of Casper, one after another"
	@echo "  qdrant-scenario — the base set of Qdrant, one after another"
	@echo "  all-base-scenarios — casper-scenario, then qdrant-scenario"
	@echo "  casper-scenario-with-parallel-writing — the set of Casper with writes during the load"
	@echo "  qdrant-scenario-with-parallel-writing — the set of Qdrant with writes during the load"
	@echo "  all-scenarios-with-parallel-writing — casper-scenario-with-parallel-writing, then qdrant-scenario-with-parallel-writing"
	@echo "  all-scenarios  — all-base-scenarios, then all-scenarios-with-parallel-writing"
	@echo ""
	@echo "Variables (override on the command line):"
	@echo "  DATASET=$(DATASET)  (needs scenarios/<dataset>/)"
	@echo "  HDF5=$(HDF5)"
	@echo "  RESULTS_DIR=$(RESULTS_DIR)"
	@echo "  USERS=$(USERS)  (one or a list: \"32 64 128\", all on one index)"
	@echo "  QUANTIZATION=$(QUANTIZATION)  (f32 | i8)"
	@echo "  RUN_TIME_SECONDS=$(RUN_TIME_SECONDS)"
	@echo "  SEARCH_LIMITS=$(SEARCH_LIMITS)"
	@echo "  EF_SEARCH=$(EF_SEARCH)"
	@echo "  QUERIES_FROM=$(QUERIES_FROM)  (train | test — where the queries come from)"
	@echo "  RECALL=$(RECALL)  (true | false — measure recall once the index is built)"
	@echo "  WRITES=$(WRITES)  (true | false — write new vectors during the load)"
	@echo "  WRITE_RPS=$(WRITE_RPS)  (requests a second, 100 when empty; needs WRITES=true)"
	@echo "  WRITE_BATCH_SIZE=$(WRITE_BATCH_SIZE)  (vectors in a request, 1 when empty; needs WRITES=true)"
	@echo "  WRITE_FIRST_ID=$(WRITE_FIRST_ID)  (id of the first vector written, 1000000000 when empty; needs WRITES=true)"
	@echo "  WRITE_IDS_PER_RUN=$(WRITE_IDS_PER_RUN)  (ids for each load, 100000000 when empty; needs WRITES=true)"
	@echo "  GT_DIR=$(GT_DIR)  (ground truth, computed once and kept)"
	@echo "  GT_METRIC=$(GT_METRIC) GT_NORMALIZATION=$(GT_NORMALIZATION) GT_QUERIES=$(GT_QUERIES) GT_K=$(GT_K)  (how it is built, from scenarios/<dataset>/dataset.mk)"
	@echo "  QDRANT_USE_OPTIMIZERS_CONFIG=$(QDRANT_USE_OPTIMIZERS_CONFIG)"
	@echo "  QDRANT_DEFAULT_SEGMENT_NUMBER=$(QDRANT_DEFAULT_SEGMENT_NUMBER)"
	@echo "  SERVER_NUMA_NODE=$(SERVER_NUMA_NODE)  (empty = no pinning)"
	@echo "  LOAD_NUMA_NODE=$(LOAD_NUMA_NODE)    (empty = no pinning)"
	@echo "  RUN_ID=<UTC start time>  (results/<RUN_ID>/<dataset>/<engine>@<version>/[<scenario>/]; one per make invocation, must not exist yet)"
	@echo "  RUN_LABEL=$(RUN_LABEL)  (optional note, kept in run.env)"
	@echo "  SERVER_RUNTIME=$(SERVER_RUNTIME)  (binary | docker — how the server is started)"
	@echo "  HWMON=$(HWMON)  (true | false — hardware trace k=<k>/hw.csv; always off with SERVER_RUNTIME=docker)"
	@echo "  SET_ULIMIT=$(SET_ULIMIT)  (true | false — set the limit of open files, ulimit -n, to ULIMIT)"
	@echo "  ULIMIT=$(ULIMIT)  (e.g. 65535; required with SET_ULIMIT=true, an error without it)"
	@echo "  CASPER_DOCKER_IMAGE=$(CASPER_DOCKER_IMAGE)"
	@echo "  QDRANT_DOCKER_IMAGE=$(QDRANT_DOCKER_IMAGE)"
	@echo "  CASPER_VERSION=$(CASPER_VERSION)"
	@echo "  QDRANT_VERSION=$(QDRANT_VERSION)"
	@echo "  HDF5_URL=$(HDF5_URL)"
	@echo "  DIST_ARCHIVE=$(DIST_ARCHIVE)"
