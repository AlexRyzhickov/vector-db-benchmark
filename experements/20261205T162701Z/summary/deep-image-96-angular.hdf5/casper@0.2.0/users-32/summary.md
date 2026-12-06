# Casper search, 5 Dec 2026

Goose final metrics after a 90 s maintain phase, 32 users, 0 failures. Casper 0.2.0, dataset deep-image-96-angular (96 dimensions). Host is 2 × AMD EPYC 9374F (32 cores per socket, 128 threads). Host CPU and Casper RSS are means over the hardware CSV sampled once per second. Source: this directory, 21:35–21:57 local time (UTC+5).

| Quant | k | RPS | Requests | Avg ms | Median ms | Max ms | CPU mean | CPU max | RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 151 932 | 13 673 882 | 0.00 | 1 | 19 | 21.4% | 21.8% | 8.54 GiB |
| f32 | 100 | 67 425 | 6 068 230 | 0.01 | 0 | 7 | 23.9% | 25.9% | 8.55 GiB |
| f32 | 1 000 | 8 825 | 794 232 | 3.13 | 3 | 14 | 24.5% | 27.2% | 8.55 GiB |
| f32 | 10 000 | 1 407 | 126 628 | 22.3 | 22 | 60 | 25.5% | 26.3% | 8.58 GiB |
| f32 | 100 000 | 174.43 | 15 699 | 184 | 180 | 339 | 25.0% | 25.1% | 8.88 GiB |
| i8 | 10 | 132 351 | 11 911 625 | 0.00 | 1 | 20 | 21.4% | 21.8% | 6.23 GiB |
| i8 | 100 | 88 406 | 7 956 537 | 0.00 | 1 | 8 | 22.9% | 23.6% | 6.23 GiB |
| i8 | 1 000 | 13 262 | 1 193 538 | 1.91 | 2 | 11 | 23.1% | 24.2% | 6.23 GiB |
| i8 | 10 000 | 1 954 | 175 888 | 15.9 | 16 | 34 | 24.9% | 25.1% | 6.24 GiB |
| i8 | 100 000 | 217.93 | 19 614 | 147 | 150 | 264 | 25.0% | 25.1% | 6.34 GiB |

RPS and latency are Goose transaction stats for the maintain phase. Avg under 1 ms is rounded to 0.00 by Goose; percentile columns in the logs were empty. CPU is the host-wide average (0–100) across 128 threads on 2 × AMD EPYC 9374F, including the load generator. RSS is Casper resident memory.

i8 / f32 RPS: k=10 → 0.87×, k=100 → 1.31×, k=1 000 → 1.50×, k=10 000 → 1.39×, k=100 000 → 1.25×.

Host CPU stays near 21–26% because that is the mean of all 128 threads. Per thread, the run mean usually sits around 15–35%. The median is 21–25% on every run. The highest single-thread mean is 65% (i8, k=100 000). At k=1 000 the spread is smallest: every thread averages at least 13.7%, and none reaches 42%. Pairing SMT siblings (0 with 64 … 63 with 127), a physical core’s average has the same shape, with a median of about 22–26%. The two sockets stay within a few points, except f32 at k=100 000 (socket 0 about 20%, socket 1 about 30%).

| Quant | k | Thread min | Thread p50 | Thread p90 | Thread max |
| --- | ---: | ---: | ---: | ---: | ---: |
| f32 | 10 | 1.0% | 21.1% | 33.8% | 47.8% |
| f32 | 100 | 4.7% | 23.5% | 33.9% | 48.8% |
| f32 | 1 000 | 17.3% | 22.9% | 31.6% | 41.6% |
| f32 | 10 000 | 7.9% | 24.5% | 37.0% | 51.6% |
| f32 | 100 000 | 3.0% | 24.4% | 44.0% | 51.9% |
| i8 | 10 | 1.0% | 21.5% | 33.0% | 44.3% |
| i8 | 100 | 0.3% | 22.9% | 40.2% | 53.4% |
| i8 | 1 000 | 13.7% | 22.5% | 29.8% | 37.3% |
| i8 | 10 000 | 7.7% | 23.1% | 37.9% | 43.1% |
| i8 | 100 000 | 2.7% | 23.1% | 43.2% | 65.2% |

Min, p50, p90, and max are taken over the 128 thread means on 2 × AMD EPYC 9374F (32 cores per socket). Each thread mean is the average of `cpu_N` across the hardware CSV for that run.

i8 is slower than f32 at k=10 (0.87×) and faster from k=100 up, peaking at 1.50× when k=1 000. i8 holds about 6.2 GiB resident, f32 about 8.5 GiB. At k=100 000 RSS rises to 6.34 GiB and 8.88 GiB.
