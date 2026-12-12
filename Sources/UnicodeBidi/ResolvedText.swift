// The public paragraph API — M5. A resolved paragraph carries the levels,
// the visual runs, and the index maps between display positions and logical
// positions in both Unicode scalars and UTF-16 offsets.
//
// The library does not break lines: the caller gives the line ranges (a
// paragraph split into several lines is resolved per line, L1 applying to
// each range). L3 (combining marks) and L4 (mirroring) are options on the
// initializer.

/// One visual run of a resolved line: a contiguous range of the line's
/// characters (Unicode scalar indices, in logical order), the run's resolved
/// embedding level, and its display direction.
public struct VisualRun: Sendable, Hashable {
    /// The run's characters, as a range of Unicode scalar indices in logical
    /// order.
    public var range: Range<Int>
    /// The run's resolved embedding level.
    public var level: Int
    /// The run's display direction: right-to-left for odd levels,
    /// left-to-right for even ones.
    public var direction: BidiDirection

    public init(range: Range<Int>, level: Int, direction: BidiDirection) {
        self.range = range
        self.level = level
        self.direction = direction
    }
}

/// A display direction.
public enum BidiDirection: Sendable, Hashable {
    case leftToRight
    case rightToLeft
}

/// A resolved paragraph or line: the levels, the visual runs, and the index
/// maps. Positions are Unicode scalar indices; the UTF-16 maps give the same
/// positions as UTF-16 offsets into the input.
public struct ResolvedText: Sendable {
    /// The resolved level of every Unicode scalar of the resolved range;
    /// -1 for the characters X9 removes.
    public let levels: [Int]
    /// The visual runs of the resolved range, in display order.
    public let runs: [VisualRun]
    /// The visual order: the scalar indices of the resolved range, in
    /// display order (the X9-removed characters are left out).
    public let visualOrder: [Int]
    /// For each scalar index of the resolved range, its display position;
    /// -1 for the X9-removed characters.
    public let scalarToVisual: [Int]
    /// For each display position, the scalar index of the resolved range.
    public let visualToScalar: [Int]
    /// The UTF-16 offset of the start of each scalar of the input string,
    /// indexed by the input's scalar index.
    public let utf16Offsets: [Int]
    /// For each display position, the UTF-16 offset of its scalar's start.
    public let visualToUTF16: [Int]

    /// The number of Unicode scalars in the resolved range.
    public var scalarCount: Int { levels.count }
}

/// Resolve `text` into levels, visual runs, and index maps.
///
/// - Parameters:
///   - text: the input. The whole string is one paragraph unless `lines`
///     gives the line ranges.
///   - baseLevel: the paragraph's base level; nil derives it from the first
///     strong character (P2/P3).
///   - lines: the caller-given line ranges (rule L1 applies to each range as
///     one line). The library does not break lines. nil resolves the whole
///     string as one line.
///   - combineMarks: L3 option — when true, non-spacing marks join the run
///     of the character before them instead of starting a new run at their
///     own level.
///   - mirror: L4 option — when true, `mirrored` returns the text with the
///     mirroring glyphs applied to the characters of the odd-level runs.
public func resolveText(_ text: String,
                        baseLevel: Int? = nil,
                        lines: [Range<Int>]? = nil,
                        combineMarks: Bool = false,
                        mirror: Bool = false) -> ResolvedText {
    let scalars = Array(text.unicodeScalars)
    let derived = baseLevel ?? paragraphLevel(of: text)?.level ?? 0

    // The UTF-16 offset of each scalar's start.
    var utf16Offsets = [Int](repeating: 0, count: scalars.count)
    var offset = 0
    for (i, s) in scalars.enumerated() {
        utf16Offsets[i] = offset
        offset += s.value <= 0xFFFF ? 1 : 2  // astral scalars count 2
    }

    // The levels over the whole string, then sliced per line. L1 applies per
    // line range; the pipeline resolves the whole string once (the X stage
    // and the sequences are paragraph-wide) and L1 re-applies per range is
    // not right either — L1 is a line rule, so resolve each line range with
    // the paragraph base level and splice.
    var levels = [Int](repeating: 0, count: scalars.count)
    let ranges = lines ?? [0..<scalars.count]
    for range in ranges where !range.isEmpty && range.upperBound <= scalars.count {
        let lineLevels = resolveParagraphLevels(of: text, baseLevel: derived, range: range)
        for (j, level) in lineLevels.enumerated() {
            levels[range.lowerBound + j] = level
        }
    }

    // The visual order and runs over the whole resolved text (L2). The
    // library resolves each line independently; the display order of the
    // whole text is the lines in order, each line's visual order mapped back
    // to input indices.
    var displayOrder: [Int] = []
    var scalarToVisual = [Int](repeating: -1, count: scalars.count)
    var display = 0
    for range in ranges where !range.isEmpty && range.upperBound <= scalars.count {
        let lineLevels = Array(levels[range])
        let order = visualOrder(levels: lineLevels)
        for idx in order {
            let inputIndex = range.lowerBound + idx
            scalarToVisual[inputIndex] = display
            displayOrder.append(inputIndex)
            display += 1
        }
    }

    // The visual runs: maximal same-level stretches of the display order.
    var runs: [VisualRun] = []
    var k = 0
    while k < displayOrder.count {
        let level = levels[displayOrder[k]]
        var end = k + 1
        while end < displayOrder.count {
            let nextLevel = levels[displayOrder[end]]
            if combineMarks, nextLevel != level,
               isNonSpacingMark(at: displayOrder[end], in: scalars) {
                end += 1
                continue
            }
            if nextLevel != level { break }
            end += 1
        }
        let indices = displayOrder[k..<end]
        let lo = indices.min() ?? 0
        let hi = (indices.max() ?? -1) + 1
        runs.append(VisualRun(range: lo..<hi, level: level,
                              direction: level % 2 == 1 ? .rightToLeft : .leftToRight))
        k = end
    }

    let visualToScalar = displayOrder
    let visualToUTF16 = displayOrder.map { utf16Offsets[$0] }

    return ResolvedText(levels: levels, runs: runs, visualOrder: displayOrder,
                        scalarToVisual: scalarToVisual, visualToScalar: visualToScalar,
                        utf16Offsets: utf16Offsets, visualToUTF16: visualToUTF16)
}

/// True when the scalar at `index` is a non-spacing mark (L3 option).
func isNonSpacingMark(at index: Int, in scalars: [Unicode.Scalar]) -> Bool {
    guard index >= 0, index < scalars.count else { return false }
    return bidiClass(of: scalars[index]) == .nonSpacingMark
}

/// The L4 option: the text with the mirroring glyphs applied to the
/// characters of the odd-level (right-to-left) runs. Characters without a
/// Bidi_Mirroring_Glyph keep their code point.
public func mirroredText(of text: String, resolved: ResolvedText) -> String {
    var result = ""
    result.reserveCapacity(text.unicodeScalars.count)
    for (i, s) in text.unicodeScalars.enumerated() {
        if i < resolved.levels.count, resolved.levels[i] >= 0,
           resolved.levels[i] % 2 == 1,
           let glyph = mirroringGlyph(of: s) {
            result.unicodeScalars.append(glyph)
        } else {
            result.unicodeScalars.append(s)
        }
    }
    return result
}