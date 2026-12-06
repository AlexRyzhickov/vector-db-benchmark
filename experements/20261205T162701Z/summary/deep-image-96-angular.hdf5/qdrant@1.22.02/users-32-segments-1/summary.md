# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 32 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-32-segments-1](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-32-segments-1), 02:21–02:48 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is shown as Goose printed it; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 23 794 | 2 141 481 | 0.93 | 1 | 10 | 16.1% | 17.2% | 5.82 GiB |
| f32 | 100 | 17 927 | 1 613 407 | 1.28 | 1 | 18 | 21.1% | 22.2% | 5.89 GiB |
| f32 | 1 000 | 4 173 | 375 563 | 7.18 | 7 | 18 | 24.5% | 25.9% | 5.96 GiB |
| f32 | 10 000 | 675.14 | 60 763 | 47.0 | 47 | 93 | 24.8% | 26.0% | 6.60 GiB |
| f32 | 100 000 | 77.77 | 6 999 | 414 | 400 | 672 | 25.0% | 26.2% | 7.70 GiB |
| i8 | 10 | 23 589 | 2 123 017 | 0.93 | 1 | 8 | 15.6% | 16.9% | 6.99 GiB |
| i8 | 100 | 17 660 | 1 589 392 | 1.34 | 1 | 20 | 18.5% | 19.8% | 7.08 GiB |
| i8 | 1 000 | 5 074 | 456 679 | 5.82 | 6 | 25 | 23.5% | 24.7% | 7.16 GiB |
| i8 | 10 000 | 845.61 | 76 105 | 37.5 | 37 | 71 | 24.7% | 25.9% | 7.79 GiB |
| i8 | 100 000 | 90.66 | 8 159 | 355 | 350 | 587 | 24.9% | 26.1% | 8.99 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.99× |
| 100 | 0.99× |
| 1 000 | 1.22× |
| 10 000 | 1.25× |
| 100 000 | 1.17× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 13.8% | 16.3% | 17.4% | 20.5% |
| f32 | 100 | 18.9% | 21.1% | 22.3% | 24.6% |
| f32 | 1 000 | 20.4% | 24.5% | 27.5% | 29.8% |
| f32 | 10 000 | 19.6% | 24.4% | 29.1% | 37.5% |
| f32 | 100 000 | 11.1% | 25.3% | 31.7% | 37.6% |
| i8 | 10 | 13.0% | 15.5% | 17.8% | 20.0% |
| i8 | 100 | 15.8% | 18.5% | 20.8% | 24.7% |
| i8 | 1 000 | 20.4% | 23.4% | 25.6% | 26.8% |
| i8 | 10 000 | 19.5% | 24.5% | 29.0% | 32.8% |
| i8 | 100 000 | 12.5% | 24.9% | 32.8% | 37.3% |
