# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 32 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-32-server1-load0](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-32-server1-load0), 04:20–04:45 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Qdrant was pinned. The load generator on node 0 is not included. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 13 848 | 1 246 334 | 1.82 | 2 | 8 | 38.3% | 38.8% | 5.28 GiB |
| f32 | 100 | 9 511 | 855 966 | 2.87 | 3 | 14 | 73.6% | 75.3% | 5.50 GiB |
| f32 | 1 000 | 1 554 | 139 901 | 20.1 | 19 | 67 | 84.7% | 86.1% | 5.77 GiB |
| f32 | 10 000 | 219.11 | 19 720 | 146 | 150 | 299 | 98.1% | 99.4% | 6.75 GiB |
| f32 | 100 000 | 24.79 | 2 231 | 1309 | 693 | 2 422 | 99.0% | 100.0% | 11.03 GiB |
| i8 | 10 | 10 382 | 934 420 | 2.59 | 2 | 13 | 28.8% | 29.4% | 6.32 GiB |
| i8 | 100 | 14 000 | 1 259 995 | 1.79 | 2 | 8 | 68.7% | 69.7% | 6.51 GiB |
| i8 | 1 000 | 2 431 | 218 754 | 12.7 | 12 | 48 | 81.5% | 82.6% | 6.80 GiB |
| i8 | 10 000 | 329.47 | 29 652 | 96.9 | 96 | 206 | 95.7% | 97.9% | 7.81 GiB |
| i8 | 100 000 | 31.22 | 2 810 | 1034 | 631 | 1 671 | 97.3% | 99.6% | 12.65 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.75× |
| 100 | 1.47× |
| 1 000 | 1.56× |
| 10 000 | 1.50× |
| 100 000 | 1.26× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 37.9% | 38.3% | 38.5% | 38.6% |
| f32 | 100 | 73.1% | 73.6% | 73.9% | 74.0% |
| f32 | 1 000 | 84.0% | 84.7% | 85.0% | 85.5% |
| f32 | 10 000 | 97.9% | 98.1% | 98.3% | 98.5% |
| f32 | 100 000 | 98.5% | 99.0% | 99.3% | 99.5% |
| i8 | 10 | 27.8% | 28.9% | 29.2% | 29.5% |
| i8 | 100 | 68.3% | 68.7% | 68.9% | 69.1% |
| i8 | 1 000 | 80.9% | 81.5% | 81.8% | 82.0% |
| i8 | 10 000 | 95.1% | 95.7% | 96.0% | 96.3% |
| i8 | 100 000 | 96.3% | 97.3% | 97.9% | 98.2% |
