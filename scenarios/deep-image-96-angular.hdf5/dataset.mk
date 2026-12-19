# The dataset deep-image-96-angular: where it comes from and how its ground truth
# is built. One ground truth serves every scenario of both engines; a scenario
# only says RECALL=true. It is computed when there is none, or by `make gt`.

HDF5_URL := http://ann-benchmarks.com/deep-image-96-angular.hdf5

# Exact neighbours of the first GT_QUERIES vectors of `test` among `train`, the
# GT_K nearest of each. GT_K is the largest k a scenario can have.
GT_QUERIES := 1000
GT_K := 100000
# ip | l2 | cosine, and whether the vectors are normalized first. The vectors of
# this dataset have the length 1, so all of these give the same neighbours.
# recall.py checks them against the index before it measures.
GT_METRIC := ip
GT_NORMALIZATION := false
