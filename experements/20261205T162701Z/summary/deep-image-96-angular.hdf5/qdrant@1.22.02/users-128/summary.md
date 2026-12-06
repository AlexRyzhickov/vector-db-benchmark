# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 128 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-128](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-128), 01:44–02:08 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 7 779 | 700 145 | 16.0 | 15 | 70 | 18.8% | 20.1% | 5.66 GiB |
| f32 | 100 | 9 775 | 879 781 | 12.6 | 12 | 53 | 51.9% | 52.7% | 5.99 GiB |
| f32 | 1 000 | 2 079 | 187 118 | 61.3 | 58 | 255 | 79.2% | 80.6% | 6.59 GiB |
| f32 | 10 000 | 360.21 | 32 419 | 358 | 350 | 1 130 | 99.4% | 99.9% | 8.95 GiB |
| f32 | 100 000 | 42.31 | 3 808 | 3094 | 1 106 | 7 542 | 99.9% | 100.0% | 17.75 GiB |
| i8 | 10 | 7 910 | 711 925 | 15.7 | 15 | 66 | 15.7% | 18.2% | 6.84 GiB |
| i8 | 100 | 7 527 | 677 394 | 16.5 | 16 | 69 | 38.0% | 39.6% | 7.19 GiB |
| i8 | 1 000 | 3 309 | 297 835 | 38.3 | 36 | 169 | 74.9% | 76.1% | 7.81 GiB |
| i8 | 10 000 | 512.22 | 46 100 | 251 | 240 | 1 141 | 89.1% | 91.0% | 12.78 GiB |
| i8 | 100 000 | 50.98 | 4 588 | 2558 | 969 | 5 175 | 99.8% | 100.0% | 21.76 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 1.02× |
| 100 | 0.77× |
| 1 000 | 1.59× |
| 10 000 | 1.42× |
| 100 000 | 1.20× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 13.3% | 18.8% | 19.3% | 21.3% |
| f32 | 100 | 38.5% | 52.6% | 53.2% | 53.8% |
| f32 | 1 000 | 74.9% | 79.5% | 80.2% | 80.7% |
| f32 | 10 000 | 99.0% | 99.4% | 99.5% | 99.6% |
| f32 | 100 000 | 99.4% | 99.9% | 99.9% | 100.0% |
| i8 | 10 | 11.4% | 15.6% | 16.0% | 20.0% |
| i8 | 100 | 28.0% | 38.4% | 38.9% | 41.3% |
| i8 | 1 000 | 70.7% | 74.9% | 75.9% | 76.6% |
| i8 | 10 000 | 85.6% | 89.3% | 90.6% | 91.2% |
| i8 | 100 000 | 99.3% | 99.8% | 99.9% | 100.0% |
