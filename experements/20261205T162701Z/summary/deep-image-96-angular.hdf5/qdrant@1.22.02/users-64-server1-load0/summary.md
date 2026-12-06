# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 64 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-64-server1-load0](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-64-server1-load0), 04:54–05:19 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Qdrant was pinned. The load generator on node 0 is not included. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 10 171 | 915 424 | 5.80 | 5 | 26 | 39.1% | 40.6% | 5.24 GiB |
| f32 | 100 | 9 032 | 812 906 | 6.60 | 6 | 30 | 72.6% | 73.8% | 5.50 GiB |
| f32 | 1 000 | 1 538 | 138 391 | 41.2 | 38 | 184 | 86.0% | 87.8% | 5.88 GiB |
| f32 | 10 000 | 215.48 | 19 393 | 298 | 300 | 574 | 99.7% | 100.0% | 7.09 GiB |
| f32 | 100 000 | 24.86 | 2 237 | 2626 | 1 019 | 4 129 | 99.6% | 100.0% | 11.51 GiB |
| i8 | 10 | 10 183 | 916 434 | 5.79 | 5 | 28 | 31.5% | 32.3% | 6.31 GiB |
| i8 | 100 | 13 282 | 1 195 353 | 4.33 | 4 | 22 | 68.0% | 68.6% | 6.52 GiB |
| i8 | 1 000 | 2 400 | 215 980 | 26.2 | 24 | 105 | 82.4% | 83.6% | 6.84 GiB |
| i8 | 10 000 | 323.74 | 29 137 | 198 | 200 | 403 | 99.6% | 100.0% | 8.17 GiB |
| i8 | 100 000 | 31.16 | 2 804 | 2085 | 947 | 3 751 | 99.9% | 100.0% | 13.49 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.00× |
| 100 | 1.47× |
| 1 000 | 1.56× |
| 10 000 | 1.50× |
| 100 000 | 1.25× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 38.5% | 39.1% | 39.6% | 39.8% |
| f32 | 100 | 72.4% | 72.7% | 72.8% | 72.9% |
| f32 | 1 000 | 85.2% | 86.0% | 86.3% | 86.4% |
| f32 | 10 000 | 99.6% | 99.7% | 99.8% | 99.8% |
| f32 | 100 000 | 99.3% | 99.6% | 99.8% | 99.9% |
| i8 | 10 | 30.8% | 31.5% | 32.0% | 32.2% |
| i8 | 100 | 67.6% | 68.0% | 68.3% | 68.4% |
| i8 | 1 000 | 81.9% | 82.4% | 82.8% | 83.0% |
| i8 | 10 000 | 99.4% | 99.6% | 99.6% | 99.7% |
| i8 | 100 000 | 99.7% | 99.9% | 100.0% | 100.0% |
