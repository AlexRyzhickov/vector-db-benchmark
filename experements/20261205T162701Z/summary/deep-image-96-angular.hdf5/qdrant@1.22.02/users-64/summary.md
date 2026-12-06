# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 64 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-64](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-64), 01:11–01:35 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 7 950 | 715 535 | 7.57 | 7 | 38 | 17.5% | 20.0% | 5.53 GiB |
| f32 | 100 | 10 045 | 904 064 | 5.88 | 6 | 25 | 52.7% | 54.4% | 5.82 GiB |
| f32 | 1 000 | 2 045 | 184 066 | 30.9 | 29 | 105 | 79.1% | 80.7% | 6.31 GiB |
| f32 | 10 000 | 340.71 | 30 664 | 188 | 190 | 394 | 97.7% | 99.3% | 8.31 GiB |
| f32 | 100 000 | 40.51 | 3 646 | 1598 | 788 | 3 334 | 97.8% | 100.0% | 16.41 GiB |
| i8 | 10 | 7 992 | 719 318 | 7.52 | 7 | 37 | 14.5% | 18.1% | 6.84 GiB |
| i8 | 100 | 9 511 | 856 015 | 6.24 | 6 | 28 | 38.9% | 41.5% | 7.04 GiB |
| i8 | 1 000 | 3 188 | 286 902 | 19.6 | 19 | 74 | 74.9% | 76.6% | 7.58 GiB |
| i8 | 10 000 | 515.90 | 46 431 | 124 | 120 | 321 | 89.0% | 91.1% | 11.53 GiB |
| i8 | 100 000 | 52.33 | 4 710 | 1239 | 634 | 2 186 | 96.6% | 99.8% | 19.30 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.01× |
| 100 | 0.95× |
| 1 000 | 1.56× |
| 10 000 | 1.51× |
| 100 000 | 1.29× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 12.6% | 17.6% | 18.0% | 19.8% |
| f32 | 100 | 42.2% | 53.3% | 54.2% | 54.7% |
| f32 | 1 000 | 76.9% | 79.0% | 80.2% | 80.8% |
| f32 | 10 000 | 97.3% | 97.7% | 98.0% | 98.2% |
| f32 | 100 000 | 96.7% | 97.8% | 98.4% | 98.7% |
| i8 | 10 | 10.9% | 14.5% | 15.0% | 17.8% |
| i8 | 100 | 30.7% | 38.9% | 40.4% | 42.4% |
| i8 | 1 000 | 70.9% | 75.0% | 75.5% | 76.1% |
| i8 | 10 000 | 85.4% | 89.2% | 90.4% | 91.0% |
| i8 | 100 000 | 95.0% | 96.6% | 97.2% | 98.0% |
