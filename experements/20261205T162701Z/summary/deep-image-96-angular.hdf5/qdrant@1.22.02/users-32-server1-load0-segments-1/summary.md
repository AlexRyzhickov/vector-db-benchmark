# Qdrant, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 32 users, 0 failures. Qdrant 1.22.02, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Source: [users-32-server1-load0-segments-1](../../../../results/deep-image-96-angular.hdf5/qdrant@1.22.02/users-32-server1-load0-segments-1), 06:03–06:28 local time (UTC+5). RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is shown as Goose printed it; percentile columns in the logs were empty. CPU is the average (0–100) across the 64 threads on NUMA node 1, where Qdrant was pinned. The load generator on node 0 is not included. RSS is Qdrant resident memory.

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 27 056 | 2 435 080 | 0.73 | 1 | 4 | 31.2% | 32.1% | 5.60 GiB |
| f32 | 100 | 21 983 | 1 978 500 | 1.04 | 1 | 6 | 47.4% | 48.5% | 5.73 GiB |
| f32 | 1 000 | 4 490 | 404 112 | 6.64 | 7 | 17 | 69.5% | 70.9% | 5.82 GiB |
| f32 | 10 000 | 578.73 | 52 086 | 55.0 | 55 | 96 | 76.0% | 77.5% | 6.75 GiB |
| f32 | 100 000 | 58.34 | 5 251 | 551 | 359 | 792 | 74.6% | 76.7% | 8.47 GiB |
| i8 | 10 | 22 466 | 2 021 929 | 0.96 | 1 | 7 | 26.2% | 27.0% | 6.65 GiB |
| i8 | 100 | 23 148 | 2 083 361 | 1.01 | 1 | 15 | 38.5% | 39.9% | 6.77 GiB |
| i8 | 1 000 | 6 349 | 571 386 | 4.55 | 4 | 12 | 62.3% | 63.6% | 6.87 GiB |
| i8 | 10 000 | 824.06 | 74 165 | 38.4 | 38 | 66 | 69.2% | 70.4% | 7.84 GiB |
| i8 | 100 000 | 69.97 | 6 297 | 460 | 440 | 684 | 67.9% | 69.7% | 9.68 GiB |

| k | i8 / f32 RPS |
| ---: | ---: |
| 10 | 0.83× |
| 100 | 1.05× |
| 1 000 | 1.41× |
| 10 000 | 1.42× |
| 100 000 | 1.20× |

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 30.7% | 31.2% | 31.5% | 31.6% |
| f32 | 100 | 47.0% | 47.4% | 47.7% | 47.7% |
| f32 | 1 000 | 68.8% | 69.5% | 69.8% | 70.0% |
| f32 | 10 000 | 74.7% | 76.0% | 77.0% | 77.6% |
| f32 | 100 000 | 68.3% | 74.9% | 77.1% | 78.6% |
| i8 | 10 | 25.4% | 26.2% | 26.5% | 26.8% |
| i8 | 100 | 38.1% | 38.5% | 38.7% | 39.0% |
| i8 | 1 000 | 61.6% | 62.2% | 62.6% | 62.8% |
| i8 | 10 000 | 67.8% | 69.1% | 70.1% | 70.6% |
| i8 | 100 000 | 61.7% | 68.1% | 70.3% | 71.8% |
