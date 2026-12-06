# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 64 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-64-segments-1](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-64-segments-1), 03:01–03:29 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 23 540 | 2 118 573 | 2.22 | 2 | 14 | 20.1% | 21.6% | 6.00 GiB |
| f32 | 100 | 23 615 | 2 125 375 | 2.23 | 2 | 21 | 32.4% | 33.6% | 6.30 GiB |
| f32 | 1 000 | 8 921 | 802 903 | 6.69 | 7 | 17 | 46.2% | 47.4% | 6.45 GiB |
| f32 | 10 000 | 1 175 | 105 713 | 54.2 | 53 | 108 | 48.6% | 50.2% | 7.79 GiB |
| f32 | 100 000 | 124.99 | 11 249 | 516 | 296 | 876 | 49.4% | 50.9% | 9.67 GiB |
| i8 | 10 | 23 761 | 2 138 455 | 2.20 | 2 | 14 | 19.3% | 20.5% | 7.13 GiB |
| i8 | 100 | 21 714 | 1 954 262 | 2.46 | 2 | 21 | 28.3% | 29.8% | 7.40 GiB |
| i8 | 1 000 | 10 923 | 983 083 | 5.37 | 5 | 17 | 43.3% | 44.9% | 7.58 GiB |
| i8 | 10 000 | 1 623 | 146 069 | 39.1 | 39 | 73 | 47.9% | 49.8% | 9.04 GiB |
| i8 | 100 000 | 151.16 | 13 604 | 426 | 410 | 709 | 49.0% | 51.1% | 11.15 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.01× |
| 100 | 0.92× |
| 1 000 | 1.22× |
| 10 000 | 1.38× |
| 100 000 | 1.21× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 15.0% | 20.3% | 20.8% | 21.6% |
| f32 | 100 | 27.3% | 32.0% | 33.9% | 35.7% |
| f32 | 1 000 | 44.5% | 45.8% | 47.6% | 49.2% |
| f32 | 10 000 | 44.6% | 48.4% | 51.2% | 55.3% |
| f32 | 100 000 | 39.0% | 49.3% | 56.0% | 62.5% |
| i8 | 10 | 14.1% | 19.6% | 20.0% | 21.2% |
| i8 | 100 | 22.0% | 28.5% | 29.4% | 32.1% |
| i8 | 1 000 | 39.4% | 43.7% | 44.5% | 45.7% |
| i8 | 10 000 | 43.9% | 47.7% | 50.7% | 54.6% |
| i8 | 100 000 | 38.8% | 47.3% | 56.3% | 60.3% |
