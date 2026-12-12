// The line rules of the Unicode Bidirectional Algorithm — L1 first (M3/M4),
// L2-L4 with M5.
//
// L1 resets the levels of the characters at the end of a line and the
// separators inside it, scanned backward from the line's end:
//   - L1.1/L1.2: a segment separator (S) or paragraph separator (B) always
//     takes the paragraph level.
//   - L1.3/L1.4: a character that trails the line — a whitespace neutral
//     (WS), an isolate initiator (LRI, RLI, FSI), the isolate terminator
//     (PDI), or a character X9 removes — takes the paragraph level when it is
//     at the (logical) end of the line. The X9-removed characters are
//     transparent: they neither take the level nor break the trailing chain,
//     so a run of them after the last real character still lets the character
//     before them count as trailing.
//
// The library does not break lines: the caller gives the line ranges (M5),
// and this module resets the levels within one range. BidiTest.txt is a
// single line per the file's header, so the whole paragraph is one range.

/// Apply rule L1 to one line of a resolved paragraph: `levels` is reset in
/// place for the range `start..<end`. `types` are the original bidi classes
/// (one per scalar, before the weak/neutral resolution). `paragraphLevel` is
/// the paragraph's base level. The X9-removed characters keep their -1 level.
func applyLineRuleL1(levels: inout [Int],
                     types: [BidiClass],
                     start: Int,
                     end: Int,
                     paragraphLevel: Int) {
    var atEnd = true
    var i = end - 1
    while i >= start {
        let type = types[i]
        if type == .segmentSeparator || type == .paragraphSeparator {
            // L1.1, L1.2: S and B take the paragraph level.
            levels[i] = paragraphLevel
            atEnd = true
        } else if atEnd && isTrailingAtLineEnd(type) {
            // L1.3, L1.4: a trailing character takes the paragraph level,
            // unless it is X9-removed (those keep -1 and stay transparent).
            if !isRemovedByX9Class(type) {
                levels[i] = paragraphLevel
            }
            // atEnd stays true: removed characters do not break the chain.
        } else {
            atEnd = false
        }
        i -= 1
    }
}

/// True for the characters that trail a line at its end: the whitespace
/// neutral, the isolate initiators, the isolate terminator, and the
/// X9-removed characters (which are transparent — see `applyLineRuleL1`).
func isTrailingAtLineEnd(_ type: BidiClass) -> Bool {
    switch type {
    case .whitespaceNeutral, .leftToRightIsolate, .rightToLeftIsolate,
         .firstStrongIsolate, .popDirectionalIsolate:
        return true
    case .leftToRightEmbedding, .rightToLeftEmbedding, .popDirectionalFormat,
         .leftToRightOverride, .rightToLeftOverride, .boundaryNeutral:
        return true  // X9-removed: transparent, keep -1
    default:
        return false
    }
}

/// True for the classes X9 removes (the five explicit directional formats and
/// the boundary neutral). Used to keep their -1 level through L1.
func isRemovedByX9Class(_ type: BidiClass) -> Bool {
    switch type {
    case .leftToRightEmbedding, .rightToLeftEmbedding, .popDirectionalFormat,
         .leftToRightOverride, .rightToLeftOverride, .boundaryNeutral:
        return true
    default:
        return false
    }
}