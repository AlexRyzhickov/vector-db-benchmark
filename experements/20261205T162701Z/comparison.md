# RPS, 5 Dec 2026

Casper 0.2.0 and Qdrant 1.22.02, dataset deep-image-96-angular.

## Casper

**f32**

| Run | k=10 | k=100 | k=1 000 | k=10 000 | k=100 000 |
| --- | ---: | ---: | ---: | ---: | ---: |
| users-32 (2 numa nodes) | 151 932 | 67 425 | 8 825 | 1 407 | 174.43 |
| users-64 (2 numa nodes) | 254 389 | 121 420 | 19 968 | 2 551 | 301.70 |
| users-128 (2 numa nodes) | 218 860 | 95 925 | 22 422 | 3 199 | 376.84 |
| users-32 (1 numa node) | 153 518 | 73 779 | 13 787 | 1 683 | 192.56 |
| users-64 (1 numa node) | 247 440 | 104 066 | 16 775 | 2 115 | 250.82 |
| users-128 (1 numa node) | 356 165 | 129 352 | 17 417 | 2 149 | 252.01 |

**i8**

| Run | k=10 | k=100 | k=1 000 | k=10 000 | k=100 000 |
| --- | ---: | ---: | ---: | ---: | ---: |
| users-32 (2 numa nodes) | 132 351 | 88 406 | 13 262 | 1 954 | 217.93 |
| users-64 (2 numa nodes) | 230 061 | 164 949 | 28 511 | 3 665 | 384.88 |
| users-128 (2 numa nodes) | 220 959 | 180 244 | 27 817 | 4 991 | 539.60 |
| users-32 (1 numa node) | 143 677 | 95 790 | 20 362 | 2 423 | 254.78 |
| users-64 (1 numa node) | 243 381 | 155 110 | 25 372 | 3 024 | 320.11 |
| users-128 (1 numa node) | 257 063 | 200 818 | 26 719 | 3 060 | 321.19 |

## Qdrant

**f32**

| Run | k=10 | k=100 | k=1 000 | k=10 000 | k=100 000 |
| --- | ---: | ---: | ---: | ---: | ---: |
| users-32 (2 numa nodes) | 8 045 | 10 364 | 1 979 | 313.31 | 35.96 |
| users-64 (2 numa nodes) | 7 950 | 10 045 | 2 045 | 340.71 | 40.51 |
| users-128 (2 numa nodes) | 7 779 | 9 775 | 2 079 | 360.21 | 42.31 |
| users-32-segments-1 (2 numa nodes) | 23 794 | 17 927 | 4 173 | 675.14 | 77.77 |
| users-64-segments-1 (2 numa nodes) | 23 540 | 23 615 | 8 921 | 1 175 | 124.99 |
| users-128-segments-1 (2 numa nodes) | 22 865 | 23 823 | 11 659 | 1 528 | 163.08 |
| users-32 (1 numa node) | 13 848 | 9 511 | 1 554 | 219.11 | 24.79 |
| users-64 (1 numa node) | 10 171 | 9 032 | 1 538 | 215.48 | 24.86 |
| users-128 (1 numa node) | 10 328 | 9 470 | 1 571 | 218.37 | 14.81 |
| users-32-segments-1 (1 numa node) | 27 056 | 21 983 | 4 490 | 578.73 | 58.34 |
| users-64-segments-1 (1 numa node) | 22 685 | 26 480 | 4 885 | 635.52 | 64.26 |
| users-128-segments-1 (1 numa node) | 23 017 | 25 972 | 4 808 | 628.68 | 64.36 |

**i8**

| Run | k=10 | k=100 | k=1 000 | k=10 000 | k=100 000 |
| --- | ---: | ---: | ---: | ---: | ---: |
| users-32 (2 numa nodes) | 8 097 | 11 431 | 2 989 | 466.84 | 43.88 |
| users-64 (2 numa nodes) | 7 992 | 9 511 | 3 188 | 515.90 | 52.33 |
| users-128 (2 numa nodes) | 7 910 | 7 527 | 3 309 | 512.22 | 50.98 |
| users-32-segments-1 (2 numa nodes) | 23 589 | 17 660 | 5 074 | 845.61 | 90.66 |
| users-64-segments-1 (2 numa nodes) | 23 761 | 21 714 | 10 923 | 1 623 | 151.16 |
| users-128-segments-1 (2 numa nodes) | 22 618 | 21 523 | 13 994 | 2 290 | 201.08 |
| users-32 (1 numa node) | 10 382 | 14 000 | 2 431 | 329.47 | 31.22 |
| users-64 (1 numa node) | 10 183 | 13 282 | 2 400 | 323.74 | 31.16 |
| users-128 (1 numa node) | 10 474 | 13 606 | 2 499 | 327.44 | 31.72 |
| users-32-segments-1 (1 numa node) | 22 466 | 23 148 | 6 349 | 824.06 | 69.97 |
| users-64-segments-1 (1 numa node) | 22 646 | 31 055 | 7 340 | 928.44 | 78.42 |
| users-128-segments-1 (1 numa node) | 23 166 | 33 317 | 7 381 | 925.19 | 79.93 |

## Comparison

Casper `users-128 (1 numa node)` vs Qdrant `users-128 (1 numa node)` and Qdrant `users-128-segments-1 (1 numa node)`.

Same number of load clients, 128 (`users-128`), and the same pinning: the server on one NUMA node (NUMA node 1).

**RPS f32**

| Run                         | k=10 | k=100 | k=1 000 | k=10 000 | k=100 000 |
|-----------------------------| ---: | ---: | ---: | ---: | ---: |
| Casper                      | 356 165 | 129 352 | 17 417 | 2 149 | 252.01 |
| Qdrant                      | 10 328 | 9 470 | 1 571 | 218.37 | 14.81 |
| Qdrant (segment 1)          | 23 017 | 25 972 | 4 808 | 628.68 | 64.36 |
| Casper / Qdrant             | 34.49× | 13.66× | 11.09× | 9.84× | 17.02× |
| Casper / Qdrant (segment 1) | 15.47× | 4.98× | 3.62× | 3.42× | 3.92× |

**RPS i8**

| Run                         | k=10 | k=100 | k=1 000 | k=10 000 | k=100 000 |
|-----------------------------| ---: | ---: | ---: | ---: | ---: |
| Casper                      | 257 063 | 200 818 | 26 719 | 3 060 | 321.19 |
| Qdrant                      | 10 474 | 13 606 | 2 499 | 327.44 | 31.72 |
| Qdrant (segment 1)          | 23 166 | 33 317 | 7 381 | 925.19 | 79.93 |
| Casper / Qdrant             | 24.54× | 14.76× | 10.69× | 9.35× | 10.13× |
| Casper / Qdrant (segment 1) | 11.10× | 6.03× | 3.62× | 3.31× | 4.02× |

Casper is faster than both Qdrant and Qdrant with segment 1 at every k, for both f32 and i8 quantizations.