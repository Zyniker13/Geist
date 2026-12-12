// Paragraph splitting (P1) and the paragraph level (P2, P3) — M1.
//
// P1: split the text into paragraphs at the bidi control characters that
// end a paragraph: U+000A (LF), U+000D (CR), U+001C (FILE SEPARATOR),
// U+001D (GROUP SEPARATOR), U+001E (RECORD SEPARATOR), U+0085 (NEL),
// U+2029 (PARAGRAPH SEPARATOR). A trailing CR followed by LF is one
// separator.
//
// P2: the paragraph level comes from the first strong character (L, R, AL)
// in the paragraph; isolates (LRI/RLI/FSI) and their content are skipped
// when finding it. An explicit override (the caller's paragraph direction)
// wins.
//
// P3: when no strong character is found, the level is the default (0, LTR)
// unless an explicit override says otherwise.

/// The paragraph level: 0 is left-to-right, 1 is right-to-left.
public struct ParagraphLevel: Sendable, Hashable {
    public var level: Int
    public init(level: Int) { self.level = level }
    public var isLTR: Bool { level == 0 }
    public var isRTL: Bool { level == 1 }
}

/// Split `text` into paragraphs at the P1 separators. A trailing CR followed
/// by LF is one separator. Returns the paragraphs in order; the separators
/// are not included.
public func splitParagraphs(_ text: String) -> [String] {
    var paragraphs: [String] = []
    var current = ""
    var scalars = Array(text.unicodeScalars)
    var i = 0
    while i < scalars.count {
        let s = scalars[i]
        switch s.value {
        case 0x000A, 0x001C, 0x001D, 0x001E, 0x0085, 0x2029:
            paragraphs.append(current)
            current = ""
            i += 1
        case 0x000D:
            paragraphs.append(current)
            current = ""
            // A trailing CR followed by LF is one separator: skip the LF.
            if i + 1 < scalars.count, scalars[i + 1].value == 0x000A {
                i += 2
            } else {
                i += 1
            }
        default:
            current.unicodeScalars.append(s)
            i += 1
        }
    }
    paragraphs.append(current)
    return paragraphs
}

/// The paragraph level from the first strong character in `paragraph`,
/// skipping isolates (P2). Returns nil when no strong character is found
/// (P3: the caller applies the default or an explicit override).
///
/// `skipIsolates` walks the isolate controls (LRI U+2066, RLI U+2067, FSI
/// U+2068) and their matching PDI (U+2069), so a strong character inside an
/// isolate does not set the paragraph level. An isolate that is never closed
/// skips to the end of the paragraph.
public func paragraphLevel(of paragraph: String) -> ParagraphLevel? {
    let scalars = Array(paragraph.unicodeScalars)
    var i = 0
    var isolateDepth = 0
    while i < scalars.count {
        let s = scalars[i]
        switch s.value {
        case 0x2066, 0x2067, 0x2068:  // LRI, RLI, FSI
            isolateDepth += 1
            i += 1
        case 0x2069:  // PDI
            if isolateDepth > 0 { isolateDepth -= 1 }
            i += 1
        case 0x202A, 0x202B, 0x202C, 0x202D, 0x202E:
            // Embedding/override controls are not strong characters for P2;
            // they are handled in M2. Skip them here.
            i += 1
        default:
            let cls = bidiClass(of: s)
            switch cls {
            case .leftToRight:
                if isolateDepth == 0 { return ParagraphLevel(level: 0) }
                i += 1
            case .rightToLeft, .arabicLetter:
                if isolateDepth == 0 { return ParagraphLevel(level: 1) }
                i += 1
            default:
                i += 1
            }
        }
    }
    return nil
}