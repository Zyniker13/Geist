# Performance

Numbers are measured in **release mode only** (`swift build -c release`),
as the ROADMAP requires; debug numbers do not count toward any milestone.

## How to reproduce

```sh
swift build -c release
.build/release/bidi-benchmark          # full: 5 MB + 10 MB + growth check
.build/release/bidi-benchmark --quick  # quick mode (used by check.sh --quick)
```

The benchmark resolves and reorders a paragraph of mixed Latin, Hebrew,
Arabic, European digits, and brackets, with embeddings (LRE/PDF) and
isolates (LRI/PDI), so the weak, neutral, bracket, and explicit rules all
run. It reports the wall-clock time, the throughput, and the growth when the
input doubles from 5 MB to 10 MB. It exits non-zero when the growth exceeds
the 2.2x limit.

## Results

Measured on the development machine (Apple silicon, macOS), release mode:

| Input | Scalars | UTF-8 bytes | Time | Throughput |
|---|---|---|---|---|
| 5 MB  | 5,000,000 | 7.9 MB | 3.06 s | 2.6 MB/s |
| 10 MB | 10,000,000 | 15.7 MB | 6.13 s | 2.6 MB/s |

Growth from 5 MB to 10 MB: **2.01x** (limit 2.2x). The time is linear in the
input size: doubling the input doubles the time, so the algorithm is
O(n) on this mixed content.

The throughput is limited by the mixed content exercising every rule (the
bracket-pair stack, the isolating run sequences, and the implicit levels).
A paragraph of a single class is faster; a paragraph with no strong
characters (P3, all neutral) resolves at roughly 2.7 MB/s (3.7 s for 10 MB).

## Pathological inputs

The algorithm's limits are tested, not just documented (`PathologicalInputTests`):

- 100,000 nested isolate initiators with no PDIs: the stack caps at the depth
  limit (125) and the overflow counters track the rest; finishes in linear
  time with no stack overflow.
- 100,000 unmatched closing brackets: the bracket-pair stack caps at 63 (BD16);
  finishes in linear time with no stack overflow.
- A 10 MB paragraph with no strong characters: P3 gives the base level, every
  character is neutral; resolves in linear time (~3.7 s for 10 MB).

These run as unit tests; the benchmark above is the throughput gate.