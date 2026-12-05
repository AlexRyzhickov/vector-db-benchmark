# Scenarios. Each line starts only after the previous server has exited.
# `make all-scenarios` runs casper-scenario, then qdrant-scenario.
#
# All runs of one `make` invocation share RUN_ID (UTC start time), so a
# scenario lands in one tree; each run gets its own RUN_LABEL under it:
#   results/<RUN_ID>/<engine>/users-32/
#   results/<RUN_ID>/<engine>/users-64/
#   results/<RUN_ID>/<engine>/users-128/
#   results/<RUN_ID>/<engine>/users-32-server1-load0/
#   ...
# Qdrant runs with one segment use RUN_LABEL ...-segments-1:
#   results/<RUN_ID>/qdrant/users-32-segments-1/
#   results/<RUN_ID>/qdrant/users-32-server1-load0-segments-1/

.PHONY: all-scenarios casper-scenario qdrant-scenario

all-scenarios:
	$(MAKE) casper-scenario
	$(MAKE) qdrant-scenario

casper-scenario: $(CASPER_SERVER_DEP) $(IMPORT_BIN) $(BENCH_BIN)
	$(MAKE) bench-casper USERS=32 RUN_LABEL=users-32
	$(MAKE) bench-casper USERS=64 RUN_LABEL=users-64
	$(MAKE) bench-casper USERS=128 RUN_LABEL=users-128
	$(MAKE) bench-casper USERS=32 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 RUN_LABEL=users-32-server1-load0
	$(MAKE) bench-casper USERS=64 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 RUN_LABEL=users-64-server1-load0
	$(MAKE) bench-casper USERS=128 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 RUN_LABEL=users-128-server1-load0

qdrant-scenario: $(QDRANT_SERVER_DEP) $(IMPORT_BIN) $(BENCH_BIN)
	$(MAKE) bench-qdrant USERS=32 RUN_LABEL=users-32
	$(MAKE) bench-qdrant USERS=64 RUN_LABEL=users-64
	$(MAKE) bench-qdrant USERS=128 RUN_LABEL=users-128
	$(MAKE) bench-qdrant USERS=32 QDRANT_USE_OPTIMIZERS_CONFIG=true QDRANT_DEFAULT_SEGMENT_NUMBER=1 RUN_LABEL=users-32-segments-1
	$(MAKE) bench-qdrant USERS=64 QDRANT_USE_OPTIMIZERS_CONFIG=true QDRANT_DEFAULT_SEGMENT_NUMBER=1 RUN_LABEL=users-64-segments-1
	$(MAKE) bench-qdrant USERS=128 QDRANT_USE_OPTIMIZERS_CONFIG=true QDRANT_DEFAULT_SEGMENT_NUMBER=1 RUN_LABEL=users-128-segments-1
	$(MAKE) bench-qdrant USERS=32 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 RUN_LABEL=users-32-server1-load0
	$(MAKE) bench-qdrant USERS=64 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 RUN_LABEL=users-64-server1-load0
	$(MAKE) bench-qdrant USERS=128 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 RUN_LABEL=users-128-server1-load0
	$(MAKE) bench-qdrant USERS=32 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 QDRANT_USE_OPTIMIZERS_CONFIG=true QDRANT_DEFAULT_SEGMENT_NUMBER=1 RUN_LABEL=users-32-server1-load0-segments-1
	$(MAKE) bench-qdrant USERS=64 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 QDRANT_USE_OPTIMIZERS_CONFIG=true QDRANT_DEFAULT_SEGMENT_NUMBER=1 RUN_LABEL=users-64-server1-load0-segments-1
	$(MAKE) bench-qdrant USERS=128 SERVER_NUMA_NODE=1 LOAD_NUMA_NODE=0 QDRANT_USE_OPTIMIZERS_CONFIG=true QDRANT_DEFAULT_SEGMENT_NUMBER=1 RUN_LABEL=users-128-server1-load0-segments-1
