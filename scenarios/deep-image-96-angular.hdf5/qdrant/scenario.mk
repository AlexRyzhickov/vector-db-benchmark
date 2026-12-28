# Qdrant on deep-image-96-angular. Each scenario is one server run, one
# collection, one index, with all its settings. They are changed only here: a
# scenario refuses to start when one is passed from outside.
# `make scenario <name>` runs one, `make qdrant-scenario` the base set in this order,
# `make qdrant-scenario-with-parallel-writing` the set with writes during the load.
# A new scenario: a target <name> and its name in one of the lists. The results
# go to the directory <name>.

# The base set.
QDRANT_SCENARIOS := \
	qdrant-f32 \
	qdrant-i8 \
	qdrant-f32-segments-1 \
	qdrant-i8-segments-1 \
	qdrant-f32-numa \
	qdrant-i8-numa \
	qdrant-f32-numa-segments-1 \
	qdrant-i8-numa-segments-1

# With writes during the load.
QDRANT_SCENARIOS_WITH_PARALLEL_WRITING := \
	qdrant-f32-write-100 \
	qdrant-i8-write-100 \
	qdrant-f32-segments-1-write-100 \
	qdrant-i8-segments-1-write-100 \
	qdrant-f32-numa-write-100 \
	qdrant-i8-numa-write-100 \
	qdrant-f32-numa-segments-1-write-100 \
	qdrant-i8-numa-segments-1-write-100

qdrant-f32: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@

qdrant-i8: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@

qdrant-f32-segments-1: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@

qdrant-i8-segments-1: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@

qdrant-f32-numa: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@

qdrant-i8-numa: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@

qdrant-f32-numa-segments-1: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@

qdrant-i8-numa-segments-1: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=true \
	  WRITES=false \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@

# The base set with 100 new vectors written every second during the load.
qdrant-f32-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-i8-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-f32-segments-1-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-i8-segments-1-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE= \
	  LOAD_NUMA_NODE= \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-f32-numa-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-i8-numa-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=false \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-f32-numa-segments-1-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=f32 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535

qdrant-i8-numa-segments-1-write-100: check-scenario
	$(MAKE) bench-qdrant \
	  QUANTIZATION=i8 \
	  QDRANT_USE_OPTIMIZERS_CONFIG=true \
	  QDRANT_DEFAULT_SEGMENT_NUMBER=1 \
	  USERS="32 64 128" \
	  SEARCH_LIMITS="10 100 1000 10000 100000" \
	  EF_SEARCH="10 100 1000 10000 100000" \
	  QUERIES_FROM=train \
	  RECALL=false \
	  WRITES=true \
	  WRITE_RPS=100 \
	  WRITE_BATCH_SIZE=1 \
	  RUN_TIME_SECONDS=90 \
	  SERVER_RUNTIME=binary \
	  HWMON=true \
	  COOLDOWN_SECONDS=90 \
	  IMPORT_BATCH_SIZE=500 \
	  SERVER_NUMA_NODE=1 \
	  LOAD_NUMA_NODE=0 \
	  SCENARIO=$@ \
	  SET_ULIMIT=true \
	  ULIMIT=65535
