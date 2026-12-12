// The isolating run sequences (X10, BD13) — the structure the weak (W) and
// neutral (N) rules resolve over. M3.
//
// A level run is a maximal range of consecutive characters with the same
// embedding level, over the characters that are not removed by X9 (the five
// explicit directional formats and the boundary neutrals). An isolating run
// sequence is a level run chained with the runs of the isolates it contains:
// when a sequence ends with an isolate initiator (LRI, RLI, FSI) whose
// matching PDI is inside the paragraph, the sequence continues with the run
// of that PDI and whatever follows it at the same level, and so on.
//
// Each sequence carries its embedding level and its start-of-sequence (sos)
// and end-of-sequence (eos) sentinel types. The sos and eos come from the
// embedding levels of the sequence's neighbors before the implicit rules
// (I1, I2) raise any of them: the highest level between the sequence and the
// nearest non-removed neighbor decides the parity — odd means R, even L. A
// sequence at the paragraph edge takes the paragraph level as its neighbor.

import Foundation

/// One character's place in an isolating run sequence: its index in the
/// paragraph and its embedding level.
struct RunCharacter {
    var index: Int
    var level: Int
}

/// An isolating run sequence (BD13): the characters it covers, in paragraph
/// order, with the sequence's embedding level and its sos/eos sentinel
/// types. The sos/eos are the strong types (L or R) the W and N rules use
/// at the sequence's edges.
struct IsolatingRunSequenceEntry {
    /// The paragraph indices of the sequence's characters, in order.
    var indices: [Int]
    /// The embedding level of the sequence (the level of its first character).
    var level: Int
    /// The start-of-sequence sentinel type: .leftToRight or .rightToLeft.
    var sos: BidiClass
    /// The end-of-sequence sentinel type: .leftToRight or .rightToLeft.
    var eos: BidiClass
}

/// The characters X9 removes before the level runs are built: the five
/// explicit directional formats (LRE, RLE, PDF, LRO, RLO) and every
/// boundary-neutral character (class BN, not just U+200B — the oracle has
/// no ZWJ-between-Hebrew exception). The isolate controls (LRI, RLI, FSI,
/// PDI) are not removed; they stay in the runs and give the sos/eos their
/// isolate semantics.
func isRemovedByX9(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x202A, 0x202B, 0x202C, 0x202D, 0x202E:  // LRE, RLE, PDF, LRO, RLO
        return true
    default:
        return bidiClass(of: scalar) == .boundaryNeutral
    }
}

/// The PDI matching each isolate initiator, or -1. Matching is a stack: each
/// initiator pushes, each PDI pops the nearest open initiator, and a
/// paragraph separator (B) clears the stack. An initiator with no PDI stays
/// unmatched (-1).
func matchingPDI(_ scalars: [Unicode.Scalar]) -> [Int] {
    var matching = [Int](repeating: -1, count: scalars.count)
    var open: [Int] = []
    for (i, s) in scalars.enumerated() {
        switch s.value {
        case 0x2066, 0x2067, 0x2068:  // LRI, RLI, FSI
            open.append(i)
        case 0x2069:  // PDI
            if let last = open.popLast() { matching[last] = i }
        case 0x000A:  // B (LF): a paragraph separator clears the stack
            open.removeAll()
        default:
            break
        }
    }
    return matching
}

/// The isolating run sequences of a paragraph whose characters already carry
/// their embedding levels (`levels`, one per scalar, as `resolveLevels`
/// produces). `paragraphLevel` is the paragraph's base level, used for the
/// sos/eos of sequences at the paragraph edges.
func isolatingRunSequences(scalars: [Unicode.Scalar],
                           levels: [Int],
                           paragraphLevel: Int) -> [IsolatingRunSequenceEntry] {
    let n = scalars.count
    guard n > 0 else { return [] }
    let matching = matchingPDI(scalars)

    // The level runs: maximal ranges of consecutive non-removed characters
    // with the same level. Removed characters break nothing — they are
    // skipped, so a run spans over them.
    var runs: [[Int]] = []
    var current: [Int] = []
    var currentLevel: Int? = nil
    for i in 0..<n {
        if isRemovedByX9(scalars[i]) { continue }
        let level = levels[i]
        if let c = currentLevel, c != level {
            runs.append(current)
            current = []
        }
        current.append(i)
        currentLevel = level
    }
    if !current.isEmpty { runs.append(current) }
    guard !runs.isEmpty else { return [] }

    // Which PDIs are matched (they continue their initiator's sequence).
    var matchedPDI = [Bool](repeating: false, count: n)
    for i in 0..<n where matching[i] >= 0 { matchedPDI[matching[i]] = true }

    // The run index of each paragraph index (the run it starts, or -1).
    var runOf = [Int](repeating: -1, count: n)
    for (r, run) in runs.enumerated() { runOf[run[0]] = r }

    // Build the sequences: a run starting with a matched PDI belongs to its
    // initiator's sequence and is skipped here; otherwise the sequence starts
    // and chains through the runs of the isolates it ends with.
    var sequences: [IsolatingRunSequenceEntry] = []
    for (r, run) in runs.enumerated() {
        let first = run[0]
        if scalars[first].value == 0x2069 && matchedPDI[first] { continue }
        var sequence = run
        var last = sequence[sequence.count - 1]
        // Chain: while the sequence ends with an isolate initiator whose PDI
        // is matched, continue with the run of that PDI.
        while isIsolateInitiator(scalars[last]), matching[last] >= 0 {
            let nextRun = runOf[matching[last]]
            guard nextRun >= 0 else { break }
            sequence.append(contentsOf: runs[nextRun])
            last = sequence[sequence.count - 1]
        }
        sequences.append(IsolatingRunSequenceEntry(
            indices: sequence, level: levels[sequence[0]],
            sos: .leftToRight, eos: .leftToRight))
    }

    // The sos/eos: the parity of the highest level between the sequence and
    // its nearest non-removed neighbor (the paragraph level at the edges).
    let levelOfNeighbor: (Int, Int) -> Int = { index, step in
        var i = index + step
        while i >= 0 && i < n {
            if !isRemovedByX9(scalars[i]) { return levels[i] }
            i += step
        }
        return paragraphLevel
    }
    for k in sequences.indices {
        var seq = sequences[k]
        let first = seq.indices[0]
        let last = seq.indices[seq.indices.count - 1]
        let sosLevel = max(seq.level, levelOfNeighbor(first, -1))
        let eosLevel: Int
        if isIsolateInitiator(scalars[last]) {
            // A sequence ending with an isolate initiator takes the paragraph
            // level as its right neighbor (BD13).
            eosLevel = max(seq.level, paragraphLevel)
        } else {
            eosLevel = max(seq.level, levelOfNeighbor(last, 1))
        }
        seq.sos = (sosLevel % 2 == 1) ? .rightToLeft : .leftToRight
        seq.eos = (eosLevel % 2 == 1) ? .rightToLeft : .leftToRight
        sequences[k] = seq
    }
    return sequences
}

/// True for the isolate initiators (LRI, RLI, FSI).
func isIsolateInitiator(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x2066, 0x2067, 0x2068:
        return true
    default:
        return false
    }
}