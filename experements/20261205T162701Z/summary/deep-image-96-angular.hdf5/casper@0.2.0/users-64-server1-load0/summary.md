# Casper, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 64 users, 0 failures. Casper 0.2.0, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-64-server1-load0](../../../../results/deep-image-96-angular.hdf5/casper@0.2.0/users-64-server1-load0), 23:39–00:01 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is shown as Goose printed it; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Casper was pinned. The load generator on node 0 is not included. RSS is Casper resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 247 440 | 22 269 623 | 0.00 | 1 | 1 | 47.3% | 51.2% | 7.26 GiB |
| f32 | 100 | 104 066 | 9 365 921 | 0.02 | 1 | 3 | 74.5% | 77.3% | 7.26 GiB |
| f32 | 1 000 | 16 775 | 1 509 731 | 3.33 | 3 | 13 | 92.4% | 93.2% | 7.26 GiB |
| f32 | 10 000 | 2 115 | 190 341 | 29.8 | 30 | 82 | 97.5% | 98.3% | 7.30 GiB |
| f32 | 100 000 | 250.82 | 22 574 | 256 | 260 | 385 | 99.3% | 100.0% | 7.86 GiB |
| i8 | 10 | 243 381 | 21 904 258 | 0.00 | 1 | 2 | 49.1% | 53.2% | 5.20 GiB |
| i8 | 100 | 155 110 | 13 959 938 | 0.00 | 1 | 2 | 66.3% | 69.4% | 5.20 GiB |
| i8 | 1 000 | 25 372 | 2 283 489 | 1.99 | 2 | 9 | 87.9% | 88.8% | 5.20 GiB |
| i8 | 10 000 | 3 024 | 272 135 | 20.7 | 21 | 53 | 97.4% | 98.2% | 5.04 GiB |
| i8 | 100 000 | 320.11 | 28 810 | 200 | 200 | 282 | 99.2% | 99.9% | 5.21 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.98× |
| 100 | 1.49× |
| 1 000 | 1.51× |
| 10 000 | 1.43× |
| 100 000 | 1.28× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 42.1% | 47.9% | 48.7% | 49.1% |
| f32 | 100 | 45.7% | 77.1% | 80.0% | 99.0% |
| f32 | 1 000 | 24.6% | 96.6% | 97.4% | 100.0% |
| f32 | 10 000 | 74.2% | 98.8% | 99.5% | 100.0% |
| f32 | 100 000 | 96.8% | 99.3% | 99.7% | 99.8% |
| i8 | 10 | 40.9% | 49.5% | 51.4% | 53.0% |
| i8 | 100 | 59.5% | 67.0% | 67.6% | 67.8% |
| i8 | 1 000 | 23.2% | 95.0% | 96.2% | 99.9% |
| i8 | 10 000 | 58.5% | 98.8% | 99.2% | 100.0% |
| i8 | 100 000 | 98.6% | 99.2% | 99.7% | 99.8% |
