# Dataset: which one, and its ground truth for recall.

# The dataset a run and the scenarios are bound to. Its file name picks
# scenarios/<dataset>/ (how the ground truth is built, the scenarios, the
# collection settings) and the results directory, also when HDF5 points to a
# file elsewhere.
DATASET ?= deep-image-96-angular.hdf5
HDF5 ?= $(HERE)/$(DATASET)

# HDF5_URL and GT_*.
-include $(HERE)/scenarios/$(notdir $(HDF5))/dataset.mk

# The ground truth is kept in $(GT_DIR)/<dataset>/ and used by every later run.
GT_DIR ?= $(HERE)/gt
GT_ENV = GT_DIR="$(GT_DIR)" GT_METRIC="$(GT_METRIC)" GT_NORMALIZATION="$(GT_NORMALIZATION)" \
	 GT_QUERIES="$(GT_QUERIES)" GT_K="$(GT_K)"

.PHONY: gt

# Computes it only when there is none that fits. A run with RECALL=true does the
# same before it starts the server.
gt: $(HERE)/scripts/recall/.venv/bin/python
	@HDF5="$(HDF5)" DATASET="$(notdir $(HDF5))" $(GT_ENV) \
	 bash -c 'source ./scripts/common.sh && check_ground_truth_settings && compute_ground_truth'
