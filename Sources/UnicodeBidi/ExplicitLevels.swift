// The Unicode Bidirectional Algorithm's explicit-level and direction rules
// (X1 to X10) — M2, with the FSI first-strong rule completed in M3.
//
// This module resolves the embedding level and the effective type of every
// character in a paragraph from the explicit directional controls (LRE, RLE,
// LRO, RLO, PDF, LRI, RLI, FSI, PDI), the directional status stack with its
// depth limit (125) and overflow counters (X5a to X5c, X6a, X7), and the FSI's
// first-strong rule. X8 applies an active override to the types of the
// characters it covers; the weak (W) rules in WeakTypes.swift consume those
// types over the isolating run sequences.
//
// The removed characters (X9) and the isolating run sequences (X10, BD13)
// are built in IsolatingRunSequences.swift; the neutral (N) rules and the
// bracket-pair rules are M4.

/// The X stage's result: the embedding level and the effective type of every
/// character. Removed characters (X9) carry level -1.
struct XStageResult {
    /// One level per scalar; -1 for the X9-removed characters.
    var levels: [Int]
    /// One type per scalar, with the active override applied (X8).
    var types: [BidiClass]
}

/// Run the X stage (X1-X8) over the paragraph's scalars with the given
/// paragraph base level (from P2/P3).
func xStage(scalars: [Unicode.Scalar], baseLevel: Int) -> XStageResult {
    let n = scalars.count
    var levels = [Int](repeating: -1, count: n)
    var types = scalars.map { bidiClass(of: $0) }

    // The directional status stack: each entry is (level, override, isolate).
    // `level` is the embedding level (already raised for embeddings and
    // overrides), `override` is the override direction (nil = none, L or R),
    // and `isolate` marks isolate entries.
    struct StatusEntry {
        var level: Int
        var override: BidiClass?  // .leftToRight or .rightToLeft, nil = none
        var isolate: Bool
    }
    var stack: [StatusEntry] = [StatusEntry(level: baseLevel, override: nil, isolate: false)]

    // Overflow counters (X6a, X7): how many embedding/override and isolate
    // controls were dropped because the stack was full.
    var overflowEmbeddingCount = 0
    var overflowIsolateCount = 0
    // The isolates that were pushed successfully (X6b): a PDI pops one of
    // these; an unmatched PDI (no initiator) does nothing.
    var validIsolateCount = 0

    // The maximum depth of the directional status stack (X5a).
    let maxDepth = 125

    var i = 0
    while i < n {
        let s = scalars[i]
        let top = stack[stack.count - 1]

        switch s.value {
        case 0x202A, 0x202B, 0x202D, 0x202E:
            // LRE, RLE, LRO, RLO (X1-X4): the pushed level is raised —
            // next even for LRE/LRO, next odd for RLE/RLO — and an override
            // also carries its direction, which X8 applies to the types of
            // the characters it covers. The control itself takes the level
            // of the entry it pushes from.
            let rtl = (s.value == 0x202B || s.value == 0x202E)
            let newLevel = rtl ? nextOddLevel(top.level) : nextEvenLevel(top.level)
            levels[i] = top.level
            if newLevel <= maxDepth && overflowIsolateCount == 0 && overflowEmbeddingCount == 0 {
                let ov: BidiClass?
                switch s.value {
                case 0x202D: ov = .leftToRight   // LRO
                case 0x202E: ov = .rightToLeft   // RLO
                default: ov = nil                // LRE, RLE
                }
                stack.append(StatusEntry(level: newLevel, override: ov, isolate: false))
            } else if overflowIsolateCount == 0 {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x2066, 0x2067, 0x2068:
            // LRI, RLI, FSI (X6a): the isolate's level is raised — next even
            // for LRI, and for FSI when its first strong is R/AL; an FSI
            // with no strong inside behaves like an LRI. X8 gives the
            // initiator the active override's type.
            levels[i] = top.level
            if let ov = top.override { types[i] = ov }
            let rtl: Bool
            switch s.value {
            case 0x2066: rtl = false                    // LRI
            case 0x2067: rtl = true                     // RLI
            default: rtl = firstStrongDirection(in: scalars, from: i + 1) == 1  // FSI
            }
            let newLevel = rtl ? nextOddLevel(top.level) : nextEvenLevel(top.level)
            if newLevel <= maxDepth && overflowIsolateCount == 0 && overflowEmbeddingCount == 0 {
                stack.append(StatusEntry(level: newLevel, override: nil, isolate: true))
                validIsolateCount += 1
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2069:
            // PDI (X6b): pop the isolate entries back to the initiator. An
            // overflowed isolate just decrements the counter; a valid one
            // clears the embedding overflow (X7). An unmatched PDI (no
            // initiator was pushed) does nothing and keeps the enclosing
            // level. X8 gives the PDI the type of the entry it pops to (the
            // enclosing override, if any), read after the pop.
            if overflowIsolateCount > 0 {
                overflowIsolateCount -= 1
            } else if validIsolateCount > 0 {
                overflowEmbeddingCount = 0
                while !stack[stack.count - 1].isolate, stack.count > 1 {
                    stack.removeLast()
                }
                if stack[stack.count - 1].isolate {
                    stack.removeLast()
                    validIsolateCount -= 1
                }
            }
            levels[i] = stack[stack.count - 1].level
            if let ov = stack[stack.count - 1].override { types[i] = ov }
            i += 1

        case 0x202C:
            // PDF (X7a, X7b): an overflowed isolate makes it a no-op; an
            // embedding overflow decrements; otherwise a non-isolate entry
            // pops. The control takes the level of the entry it stays in.
            levels[i] = top.level
            if overflowIsolateCount > 0 {
                // nothing
            } else if overflowEmbeddingCount > 0 {
                overflowEmbeddingCount -= 1
            } else if !top.isolate && stack.count > 1 {
                stack.removeLast()
            }
            i += 1

        case 0x000A:  // B: the paragraph separator takes the paragraph level
            levels[i] = baseLevel
            i += 1

        default:
            // A non-control character (X8): its level is the top of the
            // stack; an active override rewrites its type, not its level.
            levels[i] = top.level
            if let ov = top.override { types[i] = ov }
            i += 1
        }
    }

    return XStageResult(levels: levels, types: types)
}

/// Resolve the embedding level of every character in `paragraph`, given the
/// paragraph's base level (from P2/P3). Returns one level per Unicode scalar
/// in the paragraph: the characters X9 removes (the five explicit directional
/// formats and the boundary neutrals) get -1, and every other character gets
/// its embedding level — the stack top, adjusted by an active override (X8).
///
/// This is the X stage alone. The full resolution (weak, neutral, and
/// implicit rules) is `resolveParagraphLevels` in ResolvedLevels.swift.
public func resolveLevels(of paragraph: String, baseLevel: Int) -> [Int] {
    xStage(scalars: Array(paragraph.unicodeScalars), baseLevel: baseLevel).levels
}

/// The first strong character direction inside an isolate: scan from `start`
/// for the first L, R, or AL, skipping nested isolates and their content.
/// Returns 1 for R/AL, 0 for L, or nil when the isolate ends (or the
/// paragraph does) with no strong character.
func firstStrongDirection(in scalars: [Unicode.Scalar], from start: Int) -> Int? {
    var i = start
    var depth = 0
    while i < scalars.count {
        let s = scalars[i]
        switch s.value {
        case 0x2066, 0x2067, 0x2068:  // LRI, RLI, FSI
            depth += 1
            i += 1
        case 0x2069:  // PDI
            if depth == 0 { return nil }  // the isolate ended with no strong
            depth -= 1
            i += 1
        case 0x000A:  // B: the paragraph ends
            return nil
        default:
            let cls = bidiClass(of: s)
            switch cls {
            case .leftToRight:
                if depth == 0 { return 0 }
                i += 1
            case .rightToLeft, .arabicLetter:
                if depth == 0 { return 1 }
                i += 1
            default:
                i += 1
            }
        }
    }
    return nil
}

/// The next even level >= the given level (for LRE/LRI and even overrides).
func nextEvenLevel(_ level: Int) -> Int {
    level % 2 == 0 ? level + 2 : level + 1
}

/// The next odd level >= the given level (for RLE/RLI and odd overrides).
func nextOddLevel(_ level: Int) -> Int {
    level % 2 == 1 ? level + 2 : level + 1
}