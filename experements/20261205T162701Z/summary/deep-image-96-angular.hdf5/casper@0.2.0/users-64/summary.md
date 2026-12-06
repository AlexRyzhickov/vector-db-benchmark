# Casper, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 64 users, 0 failures. Casper 0.2.0, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-64](../../../../results/deep-image-96-angular.hdf5/casper@0.2.0/users-64), 22:06–22:29 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Casper resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 254 389 | 22 894 997 | 0.00 | 1 | 22 | 39.0% | 40.7% | 8.55 GiB |
| f32 | 100 | 121 420 | 10 927 838 | 0.00 | 1 | 19 | 47.3% | 48.3% | 8.55 GiB |
| f32 | 1 000 | 19 968 | 1 797 160 | 2.71 | 3 | 18 | 49.3% | 50.0% | 8.56 GiB |
| f32 | 10 000 | 2 551 | 229 620 | 24.6 | 24 | 76 | 49.8% | 50.1% | 8.60 GiB |
| f32 | 100 000 | 301.70 | 27 153 | 213 | 210 | 437 | 49.9% | 50.2% | 9.19 GiB |
| i8 | 10 | 230 061 | 20 705 462 | 0.00 | 1 | 20 | 37.7% | 39.2% | 6.54 GiB |
| i8 | 100 | 164 949 | 14 845 453 | 0.00 | 1 | 19 | 45.8% | 46.9% | 6.54 GiB |
| i8 | 1 000 | 28 511 | 2 565 963 | 1.76 | 2 | 13 | 48.8% | 49.9% | 6.54 GiB |
| i8 | 10 000 | 3 665 | 329 846 | 17.0 | 17 | 36 | 49.8% | 50.1% | 6.51 GiB |
| i8 | 100 000 | 384.88 | 34 639 | 166 | 160 | 317 | 49.9% | 50.2% | 6.60 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.90× |
| 100 | 1.36× |
| 1 000 | 1.43× |
| 10 000 | 1.44× |
| 100 000 | 1.28× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 18.8% | 39.9% | 49.9% | 55.3% |
| f32 | 100 | 11.0% | 51.4% | 72.4% | 77.5% |
| f32 | 1 000 | 7.3% | 51.2% | 83.9% | 92.2% |
| f32 | 10 000 | 10.7% | 49.7% | 76.6% | 95.8% |
| f32 | 100 000 | 21.3% | 49.8% | 67.2% | 80.5% |
| i8 | 10 | 23.6% | 38.1% | 46.5% | 54.4% |
| i8 | 100 | 12.9% | 45.4% | 66.8% | 71.9% |
| i8 | 1 000 | 15.4% | 50.4% | 73.9% | 84.1% |
| i8 | 10 000 | 13.8% | 50.1% | 74.4% | 85.9% |
| i8 | 100 000 | 17.2% | 49.7% | 71.2% | 83.5% |
