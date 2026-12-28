# make scenario <name> [<name>...]  — the named scenarios
# make casper-scenario | qdrant-scenario | all-base-scenarios  — the base set
# make casper-scenario-with-parallel-writing | qdrant-scenario-with-parallel-writing |
#      all-scenarios-with-parallel-writing  — the set with writes during the load
# make all-scenarios  — both sets
#
# Scenarios of the dataset. The runs and all their settings are in
#   scenarios/<dataset>/<engine>/scenario.mk
# next to the create collection requests (*.json); what all of them share, the
# ground truth, is in scenarios/<dataset>/dataset.mk. <dataset> is the HDF5 file
# name, see DATASET in dataset.mk.

SCENARIO_FILES := $(wildcard $(HERE)/scenarios/$(notdir $(HDF5))/*/scenario.mk)

# A scenario runs exactly as it is written in the files. A setting passed on the
# command line or through the environment is an error. What stays open is where
# things are, not what is measured: DATASET, HDF5, RESULTS_DIR, GT_DIR,
# RUN_ID, LICENSE_TOKEN. For other settings use bench-casper / bench-qdrant.
SCENARIO_SETTINGS := QUANTIZATION USERS RUN_TIME_SECONDS SEARCH_LIMITS EF_SEARCH QUERIES_FROM \
	RECALL WRITES WRITE_RPS WRITE_BATCH_SIZE WRITE_FIRST_ID WRITE_IDS_PER_RUN GT_METRIC GT_NORMALIZATION GT_QUERIES GT_K \
	COOLDOWN_SECONDS IMPORT_BATCH_SIZE SERVER_NUMA_NODE LOAD_NUMA_NODE SCENARIO RUN_LABEL \
	SERVER_RUNTIME HWMON SET_ULIMIT ULIMIT RUST_LOG CASPER_VERSION QDRANT_VERSION \
	CASPER_DOCKER_IMAGE QDRANT_DOCKER_IMAGE \
	QDRANT_USE_OPTIMIZERS_CONFIG QDRANT_DEFAULT_SEGMENT_NUMBER
SCENARIO_OVERRIDES := $(strip $(foreach v,$(SCENARIO_SETTINGS),$(if $(filter command environment,$(firstword $(origin $(v)))),$(v))))

-include $(SCENARIO_FILES)

BASE_SCENARIOS := $(strip $(CASPER_SCENARIOS) $(QDRANT_SCENARIOS))
SCENARIOS_WITH_PARALLEL_WRITING := $(strip $(CASPER_SCENARIOS_WITH_PARALLEL_WRITING) $(QDRANT_SCENARIOS_WITH_PARALLEL_WRITING))
SCENARIOS := $(strip $(BASE_SCENARIOS) $(SCENARIOS_WITH_PARALLEL_WRITING))

.PHONY: scenario all-scenarios all-base-scenarios casper-scenario qdrant-scenario \
	all-scenarios-with-parallel-writing casper-scenario-with-parallel-writing qdrant-scenario-with-parallel-writing \
	check-scenario $(SCENARIOS)

check-scenario: check-run-id
ifneq ($(SCENARIO_OVERRIDES),)
	@echo "ERROR: a scenario cannot be overridden, remove from the command line or the environment: $(SCENARIO_OVERRIDES)" >&2; exit 1
else
	@:
endif

# One after another, also with -j: they share the ports and the server directory.
.NOTPARALLEL:

# The words after `scenario` are goals for make too, so make runs them itself;
# here they are only checked against the list.
ifneq ($(filter scenario,$(MAKECMDGOALS)),)
SCENARIO_ARGS := $(filter-out scenario,$(MAKECMDGOALS))
SCENARIO_UNKNOWN := $(filter-out $(SCENARIOS),$(SCENARIO_ARGS))
ifeq ($(SCENARIOS),)
$(error no scenarios for the dataset, missing scenarios/$(notdir $(HDF5))/<engine>/scenario.mk)
endif
ifeq ($(SCENARIO_ARGS),)
$(error usage: make scenario <name>. Names: $(SCENARIOS))
endif
ifneq ($(SCENARIO_UNKNOWN),)
$(error unknown scenario: $(SCENARIO_UNKNOWN). Names: $(SCENARIOS))
endif

scenario: check-scenario
	@:
endif

# Both sets, the base one first.
all-scenarios: check-scenario
	@$(MAKE) scenario $(SCENARIOS)

# The base set.
all-base-scenarios: check-scenario
	@$(MAKE) scenario $(BASE_SCENARIOS)

casper-scenario: check-scenario
	@$(MAKE) scenario $(CASPER_SCENARIOS)

qdrant-scenario: check-scenario
	@$(MAKE) scenario $(QDRANT_SCENARIOS)

# With writes during the load.
all-scenarios-with-parallel-writing: check-scenario
	@$(MAKE) scenario $(SCENARIOS_WITH_PARALLEL_WRITING)

casper-scenario-with-parallel-writing: check-scenario
	@$(MAKE) scenario $(CASPER_SCENARIOS_WITH_PARALLEL_WRITING)

qdrant-scenario-with-parallel-writing: check-scenario
	@$(MAKE) scenario $(QDRANT_SCENARIOS_WITH_PARALLEL_WRITING)
