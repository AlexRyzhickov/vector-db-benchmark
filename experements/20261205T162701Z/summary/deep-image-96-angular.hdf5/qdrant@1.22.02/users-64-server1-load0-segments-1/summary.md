# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 64 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-64-server1-load0-segments-1](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-64-server1-load0-segments-1), 06:39–07:03 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Qdrant was pinned. The load generator on node 0 is not included. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 22 685 | 2 041 648 | 2.32 | 2 | 16 | 32.8% | 33.4% | 5.56 GiB |
| f32 | 100 | 26 480 | 2 383 198 | 1.92 | 2 | 10 | 64.9% | 65.9% | 5.88 GiB |
| f32 | 1 000 | 4 885 | 439 659 | 12.6 | 12 | 45 | 82.6% | 83.8% | 6.07 GiB |
| f32 | 10 000 | 635.52 | 57 197 | 101 | 99 | 234 | 98.2% | 99.1% | 6.74 GiB |
| f32 | 100 000 | 64.26 | 5 783 | 1005 | 552 | 2 053 | 99.4% | 100.0% | 9.33 GiB |
| i8 | 10 | 22 646 | 2 038 142 | 2.33 | 2 | 14 | 29.6% | 30.2% | 6.71 GiB |
| i8 | 100 | 31 055 | 2 794 938 | 1.55 | 2 | 8 | 49.3% | 50.1% | 6.99 GiB |
| i8 | 1 000 | 7 340 | 660 583 | 8.24 | 8 | 29 | 78.6% | 80.1% | 7.21 GiB |
| i8 | 10 000 | 928.44 | 83 560 | 68.6 | 67 | 148 | 97.5% | 98.5% | 7.91 GiB |
| i8 | 100 000 | 78.42 | 7 058 | 821 | 453 | 1 451 | 99.3% | 99.9% | 10.57 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.00× |
| 100 | 1.17× |
| 1 000 | 1.50× |
| 10 000 | 1.46× |
| 100 000 | 1.22× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 31.9% | 33.0% | 33.2% | 33.4% |
| f32 | 100 | 64.5% | 64.9% | 65.2% | 65.5% |
| f32 | 1 000 | 81.9% | 82.6% | 82.9% | 83.2% |
| f32 | 10 000 | 97.9% | 98.2% | 98.4% | 98.5% |
| f32 | 100 000 | 99.1% | 99.4% | 99.5% | 99.6% |
| i8 | 10 | 28.6% | 29.6% | 30.0% | 30.2% |
| i8 | 100 | 48.8% | 49.3% | 49.6% | 50.0% |
| i8 | 1 000 | 78.1% | 78.6% | 78.9% | 79.1% |
| i8 | 10 000 | 97.1% | 97.5% | 97.7% | 97.8% |
| i8 | 100 000 | 98.9% | 99.3% | 99.5% | 99.7% |
