# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 128 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-128-server1-load0](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-128-server1-load0), 05:28–05:52 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Qdrant was pinned. The load generator on node 0 is not included. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 10 328 | 929 492 | 11.9 | 11 | 44 | 35.4% | 36.5% | 5.27 GiB |
| f32 | 100 | 9 470 | 852 342 | 13.1 | 12 | 52 | 74.4% | 75.9% | 5.85 GiB |
| f32 | 1 000 | 1 571 | 141 431 | 81.2 | 77 | 297 | 87.5% | 90.2% | 6.21 GiB |
| f32 | 10 000 | 218.37 | 19 653 | 590 | 227 | 1 229 | 99.8% | 100.0% | 7.36 GiB |
| f32 | 100 000 | 14.81 | 1 333 | 9117 | 1 070 | 10 034 | 99.8% | 100.0% | 11.52 GiB |
| i8 | 10 | 10 474 | 942 695 | 11.8 | 11 | 44 | 27.1% | 27.9% | 6.38 GiB |
| i8 | 100 | 13 606 | 1 224 506 | 8.93 | 9 | 32 | 68.1% | 68.8% | 6.63 GiB |
| i8 | 1 000 | 2 499 | 224 867 | 50.9 | 48 | 199 | 86.1% | 88.9% | 7.16 GiB |
| i8 | 10 000 | 327.44 | 29 470 | 393 | 390 | 986 | 99.8% | 100.0% | 8.34 GiB |
| i8 | 100 000 | 31.72 | 2 855 | 4157 | 1 073 | 9 536 | 99.9% | 100.0% | 13.71 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.01× |
| 100 | 1.44× |
| 1 000 | 1.59× |
| 10 000 | 1.50× |
| 100 000 | 2.14× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 34.8% | 35.4% | 35.7% | 35.9% |
| f32 | 100 | 73.9% | 74.4% | 74.5% | 74.6% |
| f32 | 1 000 | 86.9% | 87.5% | 87.9% | 88.2% |
| f32 | 10 000 | 99.7% | 99.8% | 99.9% | 99.9% |
| f32 | 100 000 | 99.6% | 99.8% | 99.9% | 100.0% |
| i8 | 10 | 26.1% | 27.1% | 27.3% | 27.4% |
| i8 | 100 | 67.8% | 68.1% | 68.3% | 68.4% |
| i8 | 1 000 | 85.8% | 86.1% | 86.4% | 86.7% |
| i8 | 10 000 | 99.6% | 99.8% | 99.8% | 99.9% |
| i8 | 100 000 | 99.7% | 99.9% | 100.0% | 100.0% |
