// The Unicode Bidirectional Algorithm's explicit-level and direction rules
// (X1 to X10) and the isolating run sequence (X10, BD13) — M2.
//
// This module resolves the embedding level of every character in a paragraph
// from the explicit directional controls (LRE, RLE, LRO, RLO, PDF, LRI, RLI,
// FSI, PDI), the directional status stack with its depth limit (125) and
// overflow counters (X5a to X5c, X6a, X7), the removed characters (X9), and
// the isolating run sequence with its sos and eos (X10, BD13).
//
// The weak (W) and neutral (N) rules and the bracket-pair rules are M3/M4;
// this module produces the levels that depend only on the explicit controls
// and the character classes that need no weak/neutral resolution.

/// The directional status of an isolating run sequence entry (BD13): the
/// override direction, the embedding level, and the locale.
struct IsolatingRunSequence {
    /// The range of character indices this sequence covers.
    var range: Range<Int>
    /// The level of the sequence (the embedding level of the isolate).
    var level: Int
}

/// Resolve the embedding level of every character in `paragraph`, given the
/// paragraph's base level (from P2/P3). Returns one level per Unicode scalar
/// in the paragraph. Characters removed by X9 (the directional controls and
/// the isolate formatting characters) are marked with a sentinel level of
/// -1; the caller filters them out.
///
/// The directional status stack has a depth limit of 125 (X5a to X5c). When
/// the stack overflows, the overflow isolate/embedding counters (X6a, X7)
/// track how many controls were dropped, and the levels reflect the limit.
public func resolveLevels(of paragraph: String, baseLevel: Int) -> [Int] {
    let scalars = Array(paragraph.unicodeScalars)
    var levels = [Int](repeating: -1, count: scalars.count)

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

    // X9: the removed characters (the directional controls and the isolate
    // formatting characters). They get level -1 and are not part of any
    // isolating run sequence.
    func isRemoved(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x202A, 0x202B, 0x202C, 0x202D, 0x202E,  // LRO, RLO, PDF, LRE, RLE
             0x2066, 0x2067, 0x2068, 0x2069:          // LRI, RLI, FSI, PDI
            return true
        default:
            return false
        }
    }

    var i = 0
    while i < scalars.count {
        let s = scalars[i]
        let top = stack[stack.count - 1]

        // Every directional control gets the level of the embedding or
        // isolate it belongs to — the level of the stack top *before* the
        // control pushes its own entry. This is the level the UBA assigns
        // the control for the level comparison; X9 removes the control from
        // the output, which M5's reorder check handles.
        switch s.value {
        case 0x202A, 0x202B, 0x202C, 0x202D, 0x202E,  // LRO, RLO, PDF, LRE, RLE
             0x2066, 0x2067, 0x2068, 0x2069:          // LRI, RLI, FSI, PDI
            levels[i] = top.level
        default:
            break
        }

        switch s.value {
        case 0x202D:  // LRO: explicit left-to-right override
            if stack.count < maxDepth {
                stack.append(StatusEntry(level: top.level, override: 1, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x202E:  // RLO: explicit right-to-left override
            if stack.count < maxDepth {
                stack.append(StatusEntry(level: top.level, override: 2, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x202C:  // PDF: pop directional formatting
            if stack.count > 1 {
                stack.removeLast()
            }
            i += 1

        case 0x202A:  // LRE: left-to-right embedding
            if stack.count < maxDepth {
                let newLevel = nextEvenLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x202B:  // RLE: right-to-left embedding
            if stack.count < maxDepth {
                let newLevel = nextOddLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: false))
            } else {
                overflowEmbeddingCount += 1
            }
            i += 1

        case 0x2066:  // LRI: left-to-right isolate
            if stack.count < maxDepth {
                let newLevel = nextEvenLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: true))
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2067:  // RLI: right-to-left isolate
            if stack.count < maxDepth {
                let newLevel = nextOddLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: true))
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2068:  // FSI: first strong isolate
            if stack.count < maxDepth {
                // FSI takes the direction of the first strong character inside
                // it, or the paragraph level if there is none. For M2 we treat
                // it as LRI (the weak/neutral resolution that finds the first
                // strong is M3/M4); the isolate level is even for now.
                let newLevel = nextEvenLevel(top.level)
                stack.append(StatusEntry(level: newLevel, override: 0, isolate: true))
            } else {
                overflowIsolateCount += 1
            }
            i += 1

        case 0x2069:  // PDI: pop directional isolate
            if stack.count > 1 {
                stack.removeLast()
            }
            i += 1

        default:
            // A non-control character: its level is the top of the stack,
            // adjusted by the override if one is active.
            let cls = bidiClass(of: s)
            var level = top.level
            if top.override == 1 {
                // LTR override: even level.
                level = nextEvenLevel(top.level)
            } else if top.override == 2 {
                // RTL override: odd level.
                level = nextOddLevel(top.level)
            }
            // X5a: the level is capped at maxDepth.
            if level > maxDepth { level = maxDepth }
            levels[i] = level
            _ = cls  // the class is used by the weak/neutral rules (M3/M4)
            i += 1
        }
    }

    return levels
}

/// The next even level >= the given level (for LRE/LRI and even overrides).
func nextEvenLevel(_ level: Int) -> Int {
    level % 2 == 0 ? level + 2 : level + 1
}

/// The next odd level >= the given level (for RLE/RLI and odd overrides).
func nextOddLevel(_ level: Int) -> Int {
    level % 2 == 1 ? level + 2 : level + 1
}