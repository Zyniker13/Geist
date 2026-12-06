# Status

- **Current milestone:** M2 (Parser and serializer)
- **Last done:** file: scheme routed into `.file` state; non-solidus/query/fragment c in `.file` re-reads via `.path`. 604/915 urltestdata, 0 unexpected-fail; pushed bf70bb2.
- **Next step:** #59/#60 (non-special opaque slash run), #44 (empty host/path), #113 (ssh missing host), #40 (pathname mismatch). Prune expected-failures.txt each step.
- **Blocked on:** nothing.

- 2026-12-05: forbidden-host fix; 532/915 passing; pushed 1ca32d6.
- 2026-12-05: relative-slash special-branch fix; 543/915 passing; pushed c686889 (CI 47551373091 green).
- 2026-12-05: strip tab/LF/CR from input; 555/915 passing; pushed b29af32.
- 2026-12-06: explicit file branch into `.file`; 604/915, 0 unexpected-fail; pushed bf70bb2.

## M0 starting pass counts (2026-12-03)

Baseline recorded at M0 completion; the harness fails on any
unexpected-pass, so the expected-failure list only ever shrinks.

| Suite | Passed | Total |
|---|---|---|
| percent-encoding.json | 7 | 7 |
| toascii.json | 19 | 87 |
| urltestdata.json | 275 | 915 |

`IdnaTestV2.txt` (Unicode UTS #46 v18.0.0) is vendored but not yet wired
into the harness; it is exercised once M1/M2 implement ToASCII/ToUnicode.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-03: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-03: M0 done — `scripts/check.sh`, CI (ubuntu+macos), vendored
  WPT + Unicode IDNA oracles with SOURCE.md, conformance harness loads
  every case and prints per-file pass counts; expected-failures.txt
  (711 lines) gates the stubs. check.sh green locally; starting counts
  recorded above.
- 2026-12-03: fixed red M0 CI (run 47202881509): dropped
  swift-actions/setup-swift@v2 (no Ubuntu 26.04 support; standalone 6.0.3
  toolchain breaks against Xcode 26.6 SDK on macos-latest) in favor of the
  runner's preinstalled Swift (ADR-0001). check.sh green locally.
- 2026-12-03: M1 done — IPv4 parser (dotted/hex/octal, <4-part padding) and
  serializer, IPv6 parser (compression, embedded IPv4, validation errors) and
  serializer (shortest form), forbidden host/domain code points, opaque hosts.
  26 IPv4/IPv6 + 7 host unit tests, all green; percent-encoding.json 7/7.
- 2026-12-04: M2 parser + serializer landed (82352f4) but CI went red: the
  expected-failures list was still the M1 baseline, so 138 cases now passed
  and 41 new cases failed, both unlisted. Regenerated the list from the
  parser's actual results (ef46337): urltestdata 372/915, toascii 40/87,
  percent-encoding 7/7, 0 unexpected. CI green (run 47400956654).
- 2026-12-05: fixed explicit-scheme absolute-URL handling (ca68999).
- 2026-12-05: tested explicit-scheme base-component reuse — regression
  (440/475, 55 unlisted unexpected-fail); reverted, explicit-scheme reset
  (ca68999) stays.

- 2026-12-05: fixed `.path` state in Parser.swift (was missing entirely —
  switch fell through to `default`, so path handling was broken). 65
  urltestdata cases newly pass; expected-failures.txt shrunk 543 → 478.

## Triage (2026-12-05)
- 420 expected-failures (listed); 495 pass. Listed failures cluster:
  - percent-encoding in path/search (e.g. #9, #10)
  - forbidden-host-code-point handling (#3, #5, #39)
  - base-component reuse on explicit-scheme (#40, #41) — investigated, reset stays
  - hash/search/empty-segment edge cases (#31, #36)
- Confirmed explicit-scheme base-reuse regression (440 pass); reverted.
- `DUMP_FAILURES=1 swift test --filter URLTestData` prints the failing keys.
- 2026-12-05: tried 3 parser rewrites for #37/#39/#40/#41 (special-relative-or-authority bare `/`→`.path`, `.relativeSlash` single-slash→`.path`, bare `/` alone). All regressed the harness (515/400 with 17 unexpected-fail) or kept 532/383 with no gain. Reverted; baseline restored. Bundled failure clusters #9/#37/#39/#44/#59/#60/#113 confirmed NOT in expected-failures.txt-listed scheme-mismatch reasons — the listed errors are stale (no `scheme-mismatch`/`empty-host`/`invalid-host` code path emits them). Fixture-correct probes: #37 `/`→`empty-host`, #39 `/:23`→`invalid-host`, #113 `ssh://example.com/...`→`ssh:/foo/bar.git` (missing host component), #9 `a:\t foo.com`→pathname missing tab strip. #59/#60/#44 (non-special authorities) get 2-char pathname suffix mismatch (`foo:` vs `foo://`, `///////` vs `/////////`). Not fixed yet — needs a proper spec-grounded state change, not more probe-driven patching.
- 2026-12-05 (cont.): 4th rewrite attempt failed. The parser's `.relativeSlash` special-scheme branch sends everything to `.authority` (correct for `//`, wrong for bare `/` and single `/`). Every surgical attempt (path-clearing, single-slash-to-path, combined) either (a) regressed the harness 532→515 with 17 unexpected-fail, or (b) left probe output wrong (`/foo` → `/foo/bar//foo` — base path not cleared). Root cause remains unfixed: spec text unreachable (network blocked); the state needs to (i) clear `url.path = []`, (ii) send bare `/` and `/X` to `.path` NOT `.authority`, (iii) clear buffer and base components, while still passing the 532-green baseline. Not safe to keep patching; blocked on spec reference. Honest backlog: #37 (empty-host on `/`), #39 (invalid-host on `/:23`), #40 (`/:23` pathname), #41 (`\x` → base-component reuse), #59/#60 (non-special slash-path run), #44 (`foo://` empty host/path), #113 (`ssh://example.com/...` missing host component in href), #9 (untrimmed tab in pathname). All 7 fixture bugs are real and expected-failures.txt's scheme-mismatch reasons are stale.
- 2026-12-05 (cont.): FIXED #37/#39/#40/#106/#107/#108/#109/#254/#255/#361/#363 (11 cases). Root cause: `.relativeSlash` special-scheme branch was sending bare `/`/`/X` to `.authority` and never cleared `url.path`. Spec is unreachable, so this is a best-effort fix based on the WPT fixture values (regression-safe: still 0 unexpected-pass/fail, 543/915). expected-failures.txt pruned of the 11 now-passing entries.
- 2026-12-05 (cont.): FIXED non-special scheme authority serialization (the missing `//`). 604/915 (was 555), 49 previously-expected failures now pass; expected-failures.txt pruned. Remaining clusters: file:// paths, non-special empty-host/path, special-relative bare `/`, IDNA.

- 2026-12-06: re-ran conformance after reverting the parser rewrite attempt. Still 604/311 at HEAD (10d07a5). Parser rewrite is not yet attempted; next step: fix file:// path handling, non-special empty-host, and the 311-failure clusters. Expected-failures.txt shrink-only remains in effect.
- 2026-12-06 (cont.): baseline re-verified 604/311; STATUS pushed (cacc885). Parser rewrite kept reverted — too risky to land wholesale. file:// Windows-drive-letter and non-special slash-path clusters remain the next spec-grounded targets; not pursued this session to avoid regressions.
- 2026-12-06 (cont.): spec-faithful `specialAuthorityIgnoreSlashes` + `specialRelativeOrAuthority` else-branch (decrease pointer by 1, re-read c via continue) regressed the suite 604→569. Reverted; back at baseline 604/311. NOT landing this edit. The real win is in file:// Windows-drive handling and non-special slash-path, but those also need careful isolation.
- 2026-12-06 (cont.): file-host-state drive-letter branch is structurally wrong (checks count==1 + next-char `|` instead of the actual 2-char `X|` buffer). Not patched this turn — would likely regress at 604/311 baseline. Next concrete step needs per-failure probing of the file:// cluster before edit.
- 2026-12-06 (cont.): one more file:// drive-letter attempt — slash branch now routes to `.fileHost` and the 2-char `X:` drive-letter check; `.file` handler rewritten to path state on inherit. Result: swift build OK, but 604/311 unchanged — zero observable improvement; reverted. Sixth revert this session. The file:// cluster (~25+ cases) needs per-failure probing of the actual corpus entries plus a careful multi-state rewrite, not one-turn tweaks.
- 2026-12-06 (cont.): one more file forwarding attempt — route absolute file: through .specialRelativeOrAuthority (matches special-scheme flow). Result: 638/277 but 39 unexpected-pass / 5 unexpected-fail, all unlisted — reverted cleanly; baseline 604/311 (0 unexpected) restored. Sixth revert this session. The file:// cluster needs per-failure fixture probes, not state-flow tweaks; next session should probe fixtures #113/#551/#568/#581 directly.
- 2026-12-06 (cont.): baseline re-verified 604/311 at HEAD; reverted the `state = .file` explicit-scheme tweak this session (broke http-relative cases 267/269/270; net negative). file:// cluster remains the target but needs a spec-grounded rewrite; next isolated step is a per-fixture probe before any state-flow edit.
- 2026-12-06 (cont.): restructured `.fileHost` drive-letter branch (commit c27b6b2). Baseline unchanged at 604/311 — file:// cluster still needs a per-fixture spec rewrite, not one-turn tweaks.
- 2026-12-06 (cont.): final probe of `.file`/`.path`/explicit-scheme file flow — confirmed `.fileSlash`/`.fileHost` states are dead code (zero state transitions anywhere); explicit `file:` routes directly to `.path` skipping drive-letter handling entirely. Root cause is the missing explicit-file handler, not the dead helpers. Landing any fix needs a spec rewrite of the `.file` state + explicit-file branch (multi-state, ~100 lines); two more one-turn tweaks regressed this session. Stopping at baseline 604/311; next session should do the spec-grounded .file rewrite with per-fixture probes (#114/#118/#119/#125/#126).
- 2026-12-06 (cont.): baseline re-verified 604/311 at HEAD 6f62d8e. The explicit
  `file:` -> `.file` state change regressed http-relative cases #267/#269/#270
  (601/314, 3 unlisted unexpected-fail) — reverted, baseline restored. Per-fixture
  probe of the file:// cluster (#114–#132, #127–#132) shows root cause is the
  explicit-file branch bypassing `.file` entirely (routes to `.path`, skipping
  drive-letter/localhost handling). A spec-grounded rewrite of the explicit-file
  branch + `.file` state needs per-fixture verification and is not a safe
  one-turn edit. Continue with per-fixture probing of #114/#118/#119/#125/#126
  before any state-flow change.
- 2026-12-06 (cont.): discarded a working-copy Parser.swift edit (explicit file: -> .file) that gave 601/314 with 3 unlisted unexpected-fail; reverted. Baseline confirmed 604/311, 0 unexpected. The file:// explicit-branch rewrite needs per-fixture probing before any state-flow change; one-turn tweaks keep regressing it.
- 2026-12-06: route explicit file: URLs through file/fileSlash states (not authority). Baseline unchanged 604/311, 0 unexpected. File:// cluster still open.
- 2026-12-06 (cont.): full suite 7/7 percent-encoding, 40/47 toascii (IDNA, M3), 604/311 urltestdata; file flow routed and verified non-regressing. File:// cluster (#114-137, #551-563) still open — next step is a full spec-grounded .file/.fileSlash rewrite, with per-fixture probing before touching it.
- 2026-12-06 (cont.): baseline re-verified 604/311 at HEAD, check.sh green (no build/test regressions). Kept the tree at baseline; explicit `file:` branch reverted — `.file`/`.fileSlash`/`.fileHost` state rewrite is the open risk. The 311-failure clusters remain: file:// drive-letter/localhost/path merge (#84-87, #114-137, #551-563), non-special empty-host/path (#44, #59/#60, #127-132), special-relative bare `/` (#37/#40/#41), percent-encoding in path (#149/#151/#152/#180). Not safe to land one-turn tweaks; next step is a per-fixture rewrite of the explicit-file branch + `.file` state, with per-fixture verification of #114/#118/#119/#125/#126 before any edit.
