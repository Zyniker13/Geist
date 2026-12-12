// The bracket-pair rule (N0) of the Unicode Bidirectional Algorithm, with
// the bracket-pair identification of BD14 to BD16 — M4.
//
// A paired bracket (a character in BidiBrackets.txt with an opening or
// closing type) takes the embedding direction, unless the first strong
// character type inside the pair differs from it and the strong type before
// the pair agrees with the inside: then the pair takes the inside direction.
// Non-spacing marks that follow a bracket whose type changed take the
// bracket's resolved type.
//
// The identification (BD14-BD16):
//   - BD14: an opening bracket pushes onto a stack; a closing bracket pairs
//     with the nearest open bracket whose pair matches it, and that opening
//     is removed from the stack.
//   - BD15: the angle brackets U+2329/U+232A decompose to U+3008/U+3009, so
//     both forms pair with each other (canonical equivalents).
//   - BD16: at most 63 openings nest; beyond that the sequence's brackets
//     are not paired.

/// The canonical code point of a bracket for pairing (BD15): the angle
/// brackets U+2329/U+232A decompose to U+3008/U+3009, so they pair with the
/// composed forms.
func canonicalBracket(_ cp: UInt32) -> UInt32 {
    switch cp {
    case 0x2329: return 0x3008
    case 0x232A: return 0x3009
    default: return cp
    }
}

/// The strong type a resolved type contributes to the bracket rule: L for L;
/// R for R, EN, and AN (the numbers count as the embedding's strong type for
/// pairing); nil for everything else.
func bracketStrongType(_ type: BidiClass) -> BidiClass? {
    switch type {
    case .leftToRight: return .leftToRight
    case .rightToLeft, .europeanNumber, .arabicNumber: return .rightToLeft
    default: return nil
    }
}

/// Apply N0 to one isolating run sequence: `types` are the sequence's
/// resolved weak types (in sequence order), `codePoints` the sequence's code
/// points, `originalTypes` their original bidi classes (for the NSM check),
/// `sos` the sequence's start sentinel, and `embedding` its embedding
/// direction. The pairs' types are written into `types`.
func applyBracketPairRule(types: inout [BidiClass],
                          codePoints: [UInt32],
                          originalTypes: [BidiClass],
                          sos: BidiClass,
                          embedding: BidiClass) {
    let m = types.count
    guard m > 0 else { return }

    // BD14: identify the pairs. Openings push; closings pair with the
    // nearest matching open. BD16 stops the scan at 63 nested openings.
    var pairs: [(open: Int, close: Int)] = []
    var open: [(index: Int, pair: UInt32)] = []
    for k in 0..<m {
        guard types[k] == .otherNeutral else { continue }
        guard let s = Unicode.Scalar(codePoints[k]),
              let kind = pairedBracketType(of: s) else { continue }
        if kind == "o" {
            if open.count == 63 { break }  // BD16
            guard let pair = pairedBracket(of: s) else { continue }
            open.append((index: k, pair: canonicalBracket(pair.value)))
        } else {
            let cp = canonicalBracket(codePoints[k])
            var j = open.count - 1
            while j >= 0 {
                if open[j].pair == cp {
                    pairs.append((open: open[j].index, close: k))
                    open.removeLast(open.count - j)
                    break
                }
                j -= 1
            }
        }
    }
    pairs.sort { $0.open < $1.open }

    // Resolve each pair.
    for pair in pairs {
        let o = pair.open
        let c = pair.close
        // The first strong type inside the pair.
        var inside: BidiClass? = nil
        for k in (o + 1)..<c {
            guard let s = bracketStrongType(types[k]) else { continue }
            if s == embedding { inside = embedding; break }
            inside = s
        }
        guard let ins = inside else { continue }
        var resolved = embedding
        if ins != embedding {
            // The strong type before the pair (sos at the sequence start).
            var before = sos
            var k = o - 1
            while k >= 0 {
                if let s = bracketStrongType(types[k]) { before = s; break }
                k -= 1
            }
            resolved = (before == ins) ? ins : embedding
        }
        types[o] = resolved
        types[c] = resolved
        // Non-spacing marks that follow a changed bracket take its type: the
        // marks are identified by their ORIGINAL type (an NSM keeps its
        // original class through W1 only when it follows a strong; here we
        // check the original classes directly).
        for b in [o, c] {
            var k = b + 1
            while k < m, originalTypes[k] == .nonSpacingMark {
                types[k] = resolved
                k += 1
            }
        }
    }
}