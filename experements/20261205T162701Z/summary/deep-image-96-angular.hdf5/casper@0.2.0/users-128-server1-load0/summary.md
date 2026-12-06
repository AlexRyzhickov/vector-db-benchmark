# Casper, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 128 users, 0 failures. Casper 0.2.0, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-128-server1-load0](../../../../results/deep-image-96-angular.hdf5/casper@0.2.0/users-128-server1-load0), 00:08–00:30 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is shown as Goose printed it; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Casper was pinned. The load generator on node 0 is not included. RSS is Casper resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 356 165 | 32 054 847 | 0.00 | 1 | 4 | 59.8% | 62.6% | 7.24 GiB |
| f32 | 100 | 129 352 | 11 641 680 | 0.52 | 1 | 5 | 99.0% | 99.6% | 7.24 GiB |
| f32 | 1 000 | 17 417 | 1 567 511 | 6.87 | 7 | 14 | 99.3% | 99.8% | 7.24 GiB |
| f32 | 10 000 | 2 149 | 193 440 | 59.2 | 60 | 87 | 99.7% | 100.0% | 7.31 GiB |
| f32 | 100 000 | 252.01 | 22 681 | 511 | 207 | 663 | 99.7% | 100.0% | 7.94 GiB |
| i8 | 10 | 257 063 | 23 135 655 | 0.06 | 1 | 4 | 49.2% | 55.1% | 5.12 GiB |
| i8 | 100 | 200 818 | 18 073 654 | 0.01 | 1 | 6 | 98.2% | 99.2% | 5.02 GiB |
| i8 | 1 000 | 26 719 | 2 404 691 | 4.30 | 4 | 10 | 99.2% | 99.6% | 5.01 GiB |
| i8 | 10 000 | 3 060 | 275 375 | 41.4 | 42 | 87 | 99.7% | 100.0% | 5.03 GiB |
| i8 | 100 000 | 321.19 | 28 907 | 400 | 400 | 505 | 99.7% | 100.0% | 5.29 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.72× |
| 100 | 1.55× |
| 1 000 | 1.53× |
| 10 000 | 1.42× |
| 100 000 | 1.27× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 57.2% | 60.0% | 60.5% | 60.9% |
| f32 | 100 | 89.3% | 99.3% | 99.5% | 99.8% |
| f32 | 1 000 | 97.1% | 99.7% | 99.9% | 100.0% |
| f32 | 10 000 | 99.3% | 99.7% | 99.9% | 100.0% |
| f32 | 100 000 | 99.2% | 99.7% | 99.9% | 100.0% |
| i8 | 10 | 47.2% | 49.3% | 49.8% | 50.8% |
| i8 | 100 | 78.2% | 98.6% | 98.8% | 99.7% |
| i8 | 1 000 | 95.5% | 99.7% | 99.9% | 100.0% |
| i8 | 10 000 | 99.1% | 99.7% | 99.9% | 100.0% |
| i8 | 100 000 | 99.4% | 99.7% | 99.9% | 100.0% |
