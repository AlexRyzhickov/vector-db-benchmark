# Casper, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 128 users, 0 failures. Casper 0.2.0, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-128](../../../../results/deep-image-96-angular.hdf5/casper@0.2.0/users-128), 22:37–22:59 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is shown as Goose printed it; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Casper resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 218 860 | 19 697 367 | 0.06 | 1 | 18 | 41.8% | 45.1% | 8.55 GiB |
| f32 | 100 | 95 925 | 8 633 239 | 0.83 | 1 | 21 | 49.8% | 70.7% | 8.55 GiB |
| f32 | 1 000 | 22 422 | 2 018 010 | 5.22 | 5 | 32 | 75.5% | 78.7% | 8.56 GiB |
| f32 | 10 000 | 3 199 | 287 948 | 39.6 | 39 | 125 | 96.7% | 97.7% | 8.64 GiB |
| f32 | 100 000 | 376.84 | 33 916 | 341 | 340 | 600 | 98.2% | 99.2% | 9.75 GiB |
| i8 | 10 | 220 959 | 19 886 312 | 0.06 | 1 | 12 | 44.3% | 48.3% | 7.08 GiB |
| i8 | 100 | 180 244 | 16 221 948 | 0.10 | 1 | 9 | 67.6% | 70.5% | 7.07 GiB |
| i8 | 1 000 | 27 817 | 2 503 550 | 4.11 | 4 | 37 | 69.9% | 85.1% | 7.07 GiB |
| i8 | 10 000 | 4 991 | 449 153 | 25.2 | 25 | 73 | 97.0% | 98.4% | 6.76 GiB |
| i8 | 100 000 | 539.60 | 48 564 | 238 | 240 | 597 | 97.4% | 98.4% | 7.11 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.01× |
| 100 | 1.88× |
| 1 000 | 1.24× |
| 10 000 | 1.56× |
| 100 000 | 1.43× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 19.3% | 42.6% | 50.7% | 51.7% |
| f32 | 100 | 45.4% | 49.3% | 53.3% | 56.0% |
| f32 | 1 000 | 70.0% | 76.0% | 76.8% | 77.5% |
| f32 | 10 000 | 86.1% | 97.4% | 98.5% | 99.2% |
| f32 | 100 000 | 96.1% | 98.2% | 98.9% | 99.5% |
| i8 | 10 | 29.8% | 44.5% | 48.4% | 48.7% |
| i8 | 100 | 62.8% | 68.2% | 69.7% | 70.7% |
| i8 | 1 000 | 63.0% | 70.5% | 72.5% | 73.2% |
| i8 | 10 000 | 94.6% | 97.0% | 97.4% | 98.3% |
| i8 | 100 000 | 95.8% | 97.5% | 98.3% | 99.0% |
