# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 32 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-32](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-32), 00:39–01:03 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 8 045 | 724 034 | 3.48 | 3 | 17 | 18.2% | 19.3% | 5.53 GiB |
| f32 | 100 | 10 364 | 932 777 | 2.59 | 2 | 9 | 54.6% | 56.9% | 5.73 GiB |
| f32 | 1 000 | 1 979 | 178 110 | 15.7 | 15 | 39 | 75.7% | 77.3% | 5.99 GiB |
| f32 | 10 000 | 313.31 | 28 198 | 102 | 100 | 207 | 78.8% | 81.0% | 8.28 GiB |
| f32 | 100 000 | 35.96 | 3 236 | 900 | 576 | 1 452 | 72.4% | 78.2% | 13.62 GiB |
| i8 | 10 | 8 097 | 728 766 | 3.46 | 3 | 24 | 16.4% | 19.6% | 6.67 GiB |
| i8 | 100 | 11 431 | 1 028 767 | 2.30 | 2 | 21 | 40.4% | 42.4% | 6.86 GiB |
| i8 | 1 000 | 2 989 | 269 053 | 10.2 | 10 | 27 | 72.4% | 74.0% | 7.11 GiB |
| i8 | 10 000 | 466.84 | 42 016 | 68.3 | 67 | 141 | 73.1% | 75.9% | 9.56 GiB |
| i8 | 100 000 | 43.88 | 3 949 | 736 | 528 | 1 466 | 67.2% | 74.4% | 14.93 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.01× |
| 100 | 1.10× |
| 1 000 | 1.51× |
| 10 000 | 1.49× |
| 100 000 | 1.22× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 13.0% | 18.2% | 18.7% | 20.6% |
| f32 | 100 | 46.2% | 54.7% | 56.7% | 57.4% |
| f32 | 1 000 | 73.0% | 75.8% | 76.2% | 77.1% |
| f32 | 10 000 | 76.0% | 79.0% | 80.6% | 81.5% |
| f32 | 100 000 | 67.0% | 72.4% | 75.3% | 77.7% |
| i8 | 10 | 12.0% | 16.4% | 16.9% | 19.8% |
| i8 | 100 | 31.8% | 40.2% | 42.1% | 42.6% |
| i8 | 1 000 | 69.4% | 72.6% | 73.1% | 73.6% |
| i8 | 10 000 | 70.5% | 73.2% | 74.3% | 75.6% |
| i8 | 100 000 | 60.9% | 67.2% | 70.8% | 72.8% |
