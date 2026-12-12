// The weak-type rules (W1 to W7) of the Unicode Bidirectional Algorithm,
// resolved over the isolating run sequences — M3.
//
// The rules rewrite the types inside one isolating run sequence, in order.
// They work on a copy of the sequence's types (already adjusted by the
// active override, as X8 does) and return the resolved types; the neutral
// rules (N1, N2) and the implicit levels (I1, I2) resolve the levels from
// them in M4.
//
// The rule order matters: W2 must run before W3 (it needs AL intact), W4
// before W6 (W6 turns the leftover ES/ET/CS into ON), and W7 last (it needs
// the W2/W4/W5 results to know the last strong type).

/// Resolve the weak types of one isolating run sequence. `types` is the
/// sequence's character types (one per character, in sequence order), with
/// the override already applied (X8). `sos` and `eos` are the sequence's
/// sentinels. Returns the resolved types, one per character.
func resolveWeakTypes(_ types: [BidiClass], sos: BidiClass, eos: BidiClass) -> [BidiClass] {
    var t = types
    let m = t.count
    guard m > 0 else { return t }

    // W1: a non-spacing mark takes the type of the character before it. At
    // the start of the sequence it takes sos; after an isolate control it
    // takes ON (the mark belongs to the isolate, not to what follows).
    for k in 0..<m {
        if t[k] != .nonSpacingMark { continue }
        if k == 0 {
            t[k] = sos
        } else if isIsolateControl(t[k - 1]) {
            t[k] = .otherNeutral
        } else {
            t[k] = t[k - 1]
        }
    }

    // W2: an European number after an Arabic letter (with the Arabic letter
    // as the last strong type) takes the Arabic number type.
    var strong = sos
    for k in 0..<m {
        switch t[k] {
        case .leftToRight, .rightToLeft, .arabicLetter:
            strong = t[k]
        case .europeanNumber:
            if strong == .arabicLetter { t[k] = .arabicNumber }
        default:
            break
        }
    }

    // W3: an Arabic letter takes the right-to-left type.
    for k in 0..<m where t[k] == .arabicLetter {
        t[k] = .rightToLeft
    }

    // W4: a single European number separator between two European numbers
    // takes the European number type; a single comma separator between two
    // numbers of the same type takes that type. (Needs at least three
    // characters; shorter sequences skip it.)
    if m > 2 {
        for k in 1..<m - 1 {
            if t[k] == .europeanNumberSeparator, t[k - 1] == .europeanNumber, t[k + 1] == .europeanNumber {
                t[k] = .europeanNumber
            } else if t[k] == .commaSeparator,
                      t[k - 1] == .europeanNumber || t[k - 1] == .arabicNumber,
                      t[k + 1] == t[k - 1] {
                t[k] = t[k - 1]
            }
        }
    }

    // W5: a sequence of endpoint types adjacent to a European number (on
    // either side) takes the European number type.
    var k = 0
    while k < m {
        guard t[k] == .endpoint else { k += 1; continue }
        var end = k
        while end < m, t[end] == .endpoint { end += 1 }
        let beforeEN = k > 0 && t[k - 1] == .europeanNumber
        let afterEN = end < m && t[end] == .europeanNumber
        if beforeEN || afterEN {
            for j in k..<end { t[j] = .europeanNumber }
        }
        k = end  // the run is done; continue after it
    }

    // W6: the remaining separators and terminators take the other-neutral
    // type.
    for k in 0..<m {
        switch t[k] {
        case .europeanNumberSeparator, .endpoint, .commaSeparator:
            t[k] = .otherNeutral
        default:
            break
        }
    }

    // W7: an European number after an L (with the L as the last strong type
    // among L and R only) takes the left-to-right type.
    strong = sos
    for k in 0..<m {
        switch t[k] {
        case .leftToRight, .rightToLeft:
            strong = t[k]
        case .europeanNumber:
            if strong == .leftToRight { t[k] = .leftToRight }
        default:
            break
        }
    }

    return t
}

/// True for the controls that end or bound an isolating run sequence: the
/// isolate initiators (LRI, RLI, FSI) and the isolate terminator (PDI). W1
/// gives a non-spacing mark after one of these the other-neutral type.
func isIsolateControl(_ type: BidiClass) -> Bool {
    switch type {
    case .leftToRightIsolate, .rightToLeftIsolate, .firstStrongIsolate, .popDirectionalIsolate:
        return true
    default:
        return false
    }
}