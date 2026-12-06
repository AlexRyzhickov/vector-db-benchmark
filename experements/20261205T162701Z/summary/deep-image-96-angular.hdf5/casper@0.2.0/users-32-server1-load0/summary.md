# Casper, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 32 users, 0 failures. Casper 0.2.0, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-32-server1-load0](../../../../results/deep-image-96-angular.hdf5/casper@0.2.0/users-32-server1-load0), 23:07–23:29 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is shown as Goose printed it; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Casper was pinned. The load generator on node 0 is not included. RSS is Casper resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 153 518 | 13 816 594 | 0.00 | 1 | 3 | 26.2% | 28.8% | 7.26 GiB |
| f32 | 100 | 73 779 | 6 640 066 | 0.00 | 0 | 2 | 35.6% | 36.9% | 7.26 GiB |
| f32 | 1 000 | 13 787 | 1 240 829 | 1.80 | 2 | 5 | 47.7% | 48.1% | 7.26 GiB |
| f32 | 10 000 | 1 683 | 151 431 | 18.6 | 19 | 38 | 49.3% | 49.8% | 7.28 GiB |
| f32 | 100 000 | 192.56 | 17 330 | 166 | 170 | 251 | 49.6% | 49.9% | 7.58 GiB |
| i8 | 10 | 143 677 | 12 930 967 | 0.00 | 1 | 2 | 26.7% | 27.7% | 4.91 GiB |
| i8 | 100 | 95 790 | 8 621 058 | 0.00 | 0 | 2 | 30.9% | 33.4% | 4.90 GiB |
| i8 | 1 000 | 20 362 | 1 832 567 | 0.99 | 1 | 4 | 46.7% | 48.0% | 4.90 GiB |
| i8 | 10 000 | 2 423 | 218 087 | 12.7 | 13 | 23 | 49.4% | 49.8% | 4.83 GiB |
| i8 | 100 000 | 254.78 | 22 930 | 126 | 130 | 177 | 49.6% | 50.0% | 5.01 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.94× |
| 100 | 1.30× |
| 1 000 | 1.48× |
| 10 000 | 1.44× |
| 100 000 | 1.32× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 5.0% | 24.1% | 38.6% | 48.7% |
| f32 | 100 | 4.2% | 33.4% | 62.1% | 68.0% |
| f32 | 1 000 | 1.4% | 47.7% | 83.9% | 93.7% |
| f32 | 10 000 | 0.0% | 49.5% | 94.8% | 98.8% |
| f32 | 100 000 | 0.0% | 49.8% | 88.2% | 99.2% |
| i8 | 10 | 5.6% | 25.3% | 40.7% | 46.8% |
| i8 | 100 | 4.1% | 28.9% | 53.2% | 58.7% |
| i8 | 1 000 | 0.2% | 46.3% | 78.5% | 92.9% |
| i8 | 10 000 | 0.0% | 49.5% | 98.4% | 99.3% |
| i8 | 100 000 | 0.0% | 49.8% | 97.8% | 99.4% |
