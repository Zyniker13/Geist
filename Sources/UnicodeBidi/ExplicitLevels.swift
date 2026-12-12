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
    // `level` is the embedding level, `override` is the override direction
    // (0 = none, 1 = LTR, 2 = RTL), and `isolate` marks isolate entries.
    struct StatusEntry {
        var level: Int
        var override: Int  // 0 = none, 1 = LTR (even), 2 = RTL (odd)
        var isolate: Bool
    }
    var stack: [StatusEntry] = [StatusEntry(level: baseLevel, override: 0, isolate: false)]

    // Overflow counters (X6a, X7): how many embedding/override and isolate
    // controls were dropped because the stack was full.
    var overflowEmbeddingCount = 0
    var overflowIsolateCount = 0

    // The maximum depth of the directional status stack (X5a).
    let maxDepth = 125

    var i = 0
    while i < n {
        let s = scalars[i]
        let top = stack[stack.count - 1]

        switch s.value {
        case 0x202D:  // LRO: explicit left-to-right override
            levels[i] = top.level
            if stack.count < maxDepth {
                stack.append(StatusEntry(level: top.level, override: 1, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x202E:  // RLO: explicit right-to-left override
            levels[i] = top.level
            if stack.count < maxDepth {
                stack.append(StatusEntry(level: top.level, override: 2, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x202C:  // PDF: pop directional formatting
            levels[i] = top.level
            if overflowEmbeddingCount > 0 {
                overflowEmbeddingCount -= 1
            } else if stack.count > 1 {
                stack.removeLast()
            }
            i += 1

        case 0x202A:  // LRE: left-to-right embedding
            levels[i] = top.level
            if stack.count < maxDepth {
                let newLevel = nextEvenLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x202B:  // RLE: right-to-left embedding
            levels[i] = top.level
            if stack.count < maxDepth {
                let newLevel = nextOddLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x2066:  // LRI: left-to-right isolate
            levels[i] = top.level
            if top.override >= 1 { types[i] = top.override == 1 ? .leftToRight : .rightToLeft }
            if stack.count < maxDepth {
                let newLevel = nextEvenLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: true))
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2067:  // RLI: right-to-left isolate
            levels[i] = top.level
            if top.override >= 1 { types[i] = top.override == 1 ? .leftToRight : .rightToLeft }
            if stack.count < maxDepth {
                let newLevel = nextOddLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: true))
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2068:  // FSI: first strong isolate. Its direction is the first
            // strong character type inside the isolate (skipping nested
            // isolates), or the paragraph level's direction when there is
            // none (X8 gives the isolate's content the paragraph direction).
            levels[i] = top.level
            if top.override >= 1 { types[i] = top.override == 1 ? .leftToRight : .rightToLeft }
            let fsiRTL = (firstStrongDirection(in: scalars, from: i + 1) ?? (baseLevel % 2 == 1 ? 1 : 0)) == 1
            if stack.count < maxDepth {
                let newLevel = fsiRTL ? nextOddLevel(top.level) : nextEvenLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: true))
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2069:  // PDI: pop directional isolate
            if top.override >= 1 { types[i] = top.override == 1 ? .leftToRight : .rightToLeft }
            if stack.count > 1 {
                stack.removeLast()
            }
            levels[i] = stack[stack.count - 1].level
            i += 1

        case 0x000A:  // B: the paragraph separator takes the paragraph level
            levels[i] = baseLevel
            i += 1

        default:
            // A non-control character: its level is the top of the stack,
            // adjusted by the override if one is active (X8).
            var level = top.level
            if top.override == 1 {
                level = nextEvenLevel(top.level)
                types[i] = .leftToRight
            } else if top.override == 2 {
                level = nextOddLevel(top.level)
                types[i] = .rightToLeft
            }
            // X5a: the level is capped at maxDepth.
            if level > maxDepth { level = maxDepth }
            levels[i] = isRemovedByX9(s) ? -1 : level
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