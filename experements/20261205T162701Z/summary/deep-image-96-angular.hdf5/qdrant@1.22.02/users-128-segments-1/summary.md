# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 128 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-128-segments-1](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-128-segments-1), 03:43–04:12 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 22 865 | 2 057 861 | 5.11 | 5 | 34 | 20.6% | 22.1% | 6.25 GiB |
| f32 | 100 | 23 823 | 2 144 067 | 4.88 | 4 | 34 | 37.4% | 39.1% | 6.78 GiB |
| f32 | 1 000 | 11 659 | 1 049 316 | 10.5 | 10 | 33 | 71.4% | 72.9% | 7.31 GiB |
| f32 | 10 000 | 1 528 | 137 530 | 83.6 | 82 | 170 | 84.2% | 85.4% | 10.15 GiB |
| f32 | 100 000 | 163.08 | 14 677 | 793 | 413 | 1 396 | 91.6% | 94.3% | 11.15 GiB |
| i8 | 10 | 22 618 | 2 035 606 | 5.17 | 5 | 33 | 19.6% | 20.0% | 7.32 GiB |
| i8 | 100 | 21 523 | 1 937 045 | 5.46 | 5 | 32 | 31.8% | 32.6% | 7.90 GiB |
| i8 | 1 000 | 13 994 | 1 259 429 | 8.67 | 8 | 30 | 63.3% | 65.6% | 8.37 GiB |
| i8 | 10 000 | 2 290 | 206 077 | 55.6 | 55 | 106 | 81.7% | 83.6% | 11.48 GiB |
| i8 | 100 000 | 201.08 | 18 097 | 642 | 363 | 1 131 | 89.2% | 93.2% | 14.98 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.99× |
| 100 | 0.90× |
| 1 000 | 1.20× |
| 10 000 | 1.50× |
| 100 000 | 1.23× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 15.0% | 20.6% | 21.8% | 23.1% |
| f32 | 100 | 30.5% | 36.6% | 39.6% | 39.9% |
| f32 | 1 000 | 68.2% | 70.2% | 74.1% | 74.6% |
| f32 | 10 000 | 81.2% | 84.2% | 85.5% | 86.4% |
| f32 | 100 000 | 88.2% | 91.7% | 92.7% | 93.7% |
| i8 | 10 | 14.1% | 19.6% | 20.4% | 21.2% |
| i8 | 100 | 24.7% | 31.5% | 33.5% | 33.9% |
| i8 | 1 000 | 58.0% | 62.8% | 65.3% | 66.1% |
| i8 | 10 000 | 79.1% | 81.7% | 82.7% | 83.2% |
| i8 | 100 000 | 85.0% | 89.3% | 90.8% | 92.8% |
