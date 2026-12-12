# 0001: BidiTest.txt harness semantics

## Context

The vendored `BidiTest.txt` (Unicode 18.0.0) gave contradictory-looking
expectations: `R; 7` expects level 1 under every paragraph direction,
`L; 4` expects level 2, and `ES; 4` expects level 1 — impossible under any
single base-level mapping of the bitset. Guessing a mapping cost two wrong
harness revisions (RTL base 2, then a single preferred base).

## Decision

The harness follows the semantics that a reference implementation with the
identical vendored file and passing conformance runs uses (the ImageScript
`bidi.ts` harness, cross-checked against `BidiCharacterTest.txt` field 2:
direction 1 = RTL has resolved embedding level 1):

- Each set bit of the data line's bitset is run as its own paragraph:
  bit 1 = auto-LTR (P2/P3 from the first strong character), bit 2 = LTR
  (base 0), bit 4 = RTL (base 1).
- The block's `@Levels` must hold for every run; `x` positions are not
  compared (the UBA does not specify them).
- The M2 gate covers L, R, B, and the explicit controls only; AL is excluded
  because W3 (M3) rewrites it to R before levels resolve.

Strong-character expectations that exceed the X rules alone (the I1/I2
bumps) are M4 work and stay failing until then; the harness reports them
without failing the suite.

## Consequences

- The explicit-case count is a progress metric, not the M2 gate; the gate
  ("every line needing no weak/neutral resolution passes") is met when M4
  lands I1/I2, at which point the harness can fail on regressions.
- `BidiCharacterTest.txt` (unambiguous format: paragraph direction, resolved
  embedding level, per-character levels) is the ground truth for the
  resolver itself from M4 on.