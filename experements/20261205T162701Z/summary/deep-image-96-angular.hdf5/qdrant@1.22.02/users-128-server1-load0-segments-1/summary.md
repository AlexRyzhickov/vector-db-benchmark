# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 128 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-128-server1-load0-segments-1](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-128-server1-load0-segments-1), 07:14–07:38 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Qdrant was pinned. The load generator on node 0 is not included. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 23 017 | 2 071 532 | 5.07 | 5 | 24 | 28.7% | 29.4% | 5.69 GiB |
| f32 | 100 | 25 972 | 2 337 453 | 4.44 | 4 | 19 | 67.6% | 68.4% | 6.01 GiB |
| f32 | 1 000 | 4 808 | 432 741 | 26.2 | 24 | 122 | 84.2% | 85.9% | 6.39 GiB |
| f32 | 10 000 | 628.68 | 56 581 | 204 | 200 | 414 | 99.6% | 100.0% | 7.06 GiB |
| f32 | 100 000 | 64.36 | 5 792 | 2021 | 870 | 3 567 | 99.8% | 100.0% | 9.54 GiB |
| i8 | 10 | 23 166 | 2 084 926 | 5.04 | 5 | 23 | 25.1% | 25.6% | 6.77 GiB |
| i8 | 100 | 33 317 | 2 998 518 | 3.35 | 3 | 21 | 56.8% | 58.0% | 7.19 GiB |
| i8 | 1 000 | 7 381 | 664 294 | 16.9 | 16 | 88 | 79.7% | 81.1% | 7.35 GiB |
| i8 | 10 000 | 925.19 | 83 267 | 138 | 140 | 307 | 99.5% | 99.9% | 8.18 GiB |
| i8 | 100 000 | 79.93 | 7 194 | 1621 | 725 | 2 786 | 99.8% | 100.0% | 10.98 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.01× |
| 100 | 1.28× |
| 1 000 | 1.54× |
| 10 000 | 1.47× |
| 100 000 | 1.24× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 27.9% | 28.7% | 29.0% | 29.2% |
| f32 | 100 | 67.0% | 67.6% | 67.9% | 68.1% |
| f32 | 1 000 | 83.6% | 84.2% | 84.6% | 84.9% |
| f32 | 10 000 | 99.5% | 99.6% | 99.7% | 99.7% |
| f32 | 100 000 | 99.5% | 99.8% | 99.9% | 100.0% |
| i8 | 10 | 24.3% | 25.1% | 25.4% | 25.6% |
| i8 | 100 | 56.2% | 56.8% | 57.2% | 57.3% |
| i8 | 1 000 | 79.0% | 79.7% | 80.0% | 80.4% |
| i8 | 10 000 | 99.3% | 99.5% | 99.6% | 99.6% |
| i8 | 100 000 | 99.6% | 99.8% | 99.9% | 100.0% |
