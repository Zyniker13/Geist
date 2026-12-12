// The full level resolution of the Unicode Bidirectional Algorithm: the X
// stage (ExplicitLevels.swift), the weak rules over the isolating run
// sequences (WeakTypes.swift), the neutral rules N1 and N2, and the implicit
// levels I1 and I2. The bracket pairs (N0, BD14-BD16) are the remaining
// piece and land next; until then the pipeline runs without them.
//
// The pipeline per isolating run sequence:
//   1. the weak rules rewrite the sequence's types (W1-W7),
//   2. the neutral rules resolve each run of neutral types between the
//      strong types around it (N1: same direction on both sides takes it;
//      N2: otherwise the embedding direction),
//   3. the implicit levels raise each character's level by the parity of the
//      sequence: in an odd sequence L/EN/AN go up 1; in an even sequence R
//      goes up 1 and EN/AN go up 2 (I1, I2).
//
// The characters X9 removes (the five explicit formats and the boundary
// neutrals) end at level -1, whatever their X-stage level was.

/// Resolve the levels of every character in `paragraph`, given the
/// paragraph's base level (from P2/P3). Returns one level per Unicode scalar:
/// -1 for the X9-removed characters, the resolved level for the rest.
public func resolveParagraphLevels(of paragraph: String, baseLevel: Int) -> [Int] {
    let scalars = Array(paragraph.unicodeScalars)
    guard !scalars.isEmpty else { return [] }

    // The X stage: embedding levels and X8-adjusted types.
    let stage = xStage(scalars: scalars, baseLevel: baseLevel)
    var levels = stage.levels
    var types = stage.types

    // The isolating run sequences over the X-stage levels.
    let sequences = isolatingRunSequences(scalars: scalars, levels: levels,
                                          paragraphLevel: baseLevel)

    for seq in sequences {
        let m = seq.indices.count
        guard m > 0 else { continue }
        // The sequence's types, in sequence order.
        var t = seq.indices.map { types[$0] }

        // 1. The weak rules (W1-W7).
        t = resolveWeakTypes(t, sos: seq.sos, eos: seq.eos)

        // 2. The bracket pairs (N0, BD14-BD16): a paired bracket takes the
        // embedding direction unless the inside and the type before the pair
        // agree on the other one. The original classes identify the marks
        // that follow a changed bracket.
        let embedding: BidiClass = (seq.level % 2 == 1) ? .rightToLeft : .leftToRight
        let seqCodePoints = seq.indices.map { scalars[$0].value }
        let seqOriginalTypes = seq.indices.map { bidiClass(of: scalars[$0]) }
        applyBracketPairRule(types: &t, codePoints: seqCodePoints,
                             originalTypes: seqOriginalTypes,
                             sos: seq.sos, embedding: embedding)

        // 3. The neutral rules (N1, N2): a run of neutral types takes the
        // direction of the strong types around it, or the embedding
        // direction when they differ. The isolate controls and PDI count as
        // neutral here (their types were set by X8 or stay as controls).
        var k = 0
        while k < m {
            guard isNeutralType(t[k]) else { k += 1; continue }
            var end = k
            while end < m, isNeutralType(t[end]) { end += 1 }
            let before: BidiClass = k == 0 ? seq.sos : (t[k - 1] == .leftToRight ? .leftToRight : .rightToLeft)
            let after: BidiClass = end == m ? seq.eos : (t[end] == .leftToRight ? .leftToRight : .rightToLeft)
            let resolved = before == after ? before : embedding
            for j in k..<end { t[j] = resolved }
            k = end
        }

        // 4. The implicit levels (I1, I2).
        for j in 0..<m {
            let i = seq.indices[j]
            if levels[i] < 0 { continue }  // removed; stays -1
            if seq.level % 2 == 1 {
                switch t[j] {
                case .leftToRight, .europeanNumber, .arabicNumber:
                    levels[i] += 1
                default:
                    break
                }
            } else {
                switch t[j] {
                case .rightToLeft:
                    levels[i] += 1
                case .europeanNumber, .arabicNumber:
                    levels[i] += 2
                default:
                    break
                }
            }
        }

        // Write the resolved types back (the N rules' results feed N0 later).
        for j in 0..<m { types[seq.indices[j]] = t[j] }
    }

    // X9: the removed characters end at -1.
    for i in scalars.indices where isRemovedByX9(scalars[i]) { levels[i] = -1 }

    // L1: the line rule. BidiTest.txt is a single line per its header, so the
    // whole paragraph is one range; M5 gives the caller line ranges.
    let originalClasses = scalars.map { bidiClass(of: $0) }
    applyLineRuleL1(levels: &levels, types: originalClasses,
                    start: 0, end: scalars.count, paragraphLevel: baseLevel)
    return levels
}

/// True for the types the neutral rules (N1, N2) resolve: the separators and
/// the other neutral, plus the isolate controls and PDI (their levels come
/// from the sequence, and N0 may rewrite them later).
func isNeutralType(_ type: BidiClass) -> Bool {
    switch type {
    case .paragraphSeparator, .segmentSeparator, .whitespaceNeutral, .otherNeutral,
         .leftToRightIsolate, .rightToLeftIsolate, .firstStrongIsolate, .popDirectionalIsolate:
        return true
    default:
        return false
    }
}