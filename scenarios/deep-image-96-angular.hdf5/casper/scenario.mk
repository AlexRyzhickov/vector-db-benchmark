# Casper on deep-image-96-angular. Each scenario is one server run, one
# collection, one index, with all its settings. They are changed only here: a
# scenario refuses to start when one is passed from outside.
# `make scenario <name>` runs one, `make casper-scenario` the base set in this order,
# `make casper-scenario-with-parallel-writing` the set with writes during the load.
# A new scenario: a target <name> and its name in one of the lists.

# The base set.
CASPER_SCENARIOS := \
	casper-f32 \
	casper-i8 \
	casper-f32-numa \
	casper-i8-numa

# With writes during the load.
CASPER_SCENARIOS_WITH_PARALLEL_WRITING := \
	casper-f32-write-100 \
	casper-i8-write-100 \
	casper-f32-numa-write-100 \
	casper-i8-numa-write-100

casper-f32: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=f32 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  RUN_LABEL=

casper-i8: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=i8 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  RUN_LABEL=

casper-f32-numa: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=f32 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  RUN_LABEL=server1-load0

casper-i8-numa: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=i8 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  RUN_LABEL=server1-load0

# The base set with 100 new vectors written every second during the load.
# The collection is <f32|i8>-write.json: max_size leaves room for them.
casper-f32-write-100: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=f32 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  RUN_LABEL=write-100

casper-i8-write-100: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=i8 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  RUN_LABEL=write-100

casper-f32-numa-write-100: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=f32 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  RUN_LABEL=server1-load0-write-100

casper-i8-numa-write-100: check-scenario
	$(MAKE) bench-casper \
	  QUANTIZATION=i8 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=60 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  RUN_LABEL=server1-load0-write-100
