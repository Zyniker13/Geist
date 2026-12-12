// The visual order of a line — rule L2 of the Unicode Bidirectional
// Algorithm — M5.
//
// L2 reverses the runs of characters at each level, from the highest level
// down to the lowest odd level: a run of characters at level n or higher is
// reversed when the pass reaches level n. The characters X9 removes (level
// -1) take no part. The result is the indices of the line's characters, from
// left to right as displayed.

/// The visual order of one line: the indices of the characters with a
/// resolved level >= 0, ordered from left to right as displayed. Runs at
/// each level are reversed from the highest level down to the lowest odd
/// level (L2).
public func visualOrder(levels: [Int]) -> [Int] {
    var order: [Int] = []
    order.reserveCapacity(levels.count)
    for (i, level) in levels.enumerated() where level >= 0 {
        order.append(i)
    }
    guard !order.isEmpty else { return order }

    var highest = 0
    var lowestOdd: Int? = nil
    for i in order {
        highest = max(highest, levels[i])
        if levels[i] % 2 == 1 {
            if let o = lowestOdd { lowestOdd = min(o, levels[i]) } else { lowestOdd = levels[i] }
        }
    }
    guard let lowestOdd else { return order }  // no odd level: nothing reverses

    // From the highest level down to the lowest odd one, reverse every run
    // of characters at that level or higher.
    var level = highest
    while level >= lowestOdd {
        var k = 0
        while k < order.count {
            guard levels[order[k]] >= level else { k += 1; continue }
            var end = k
            while end < order.count, levels[order[end]] >= level { end += 1 }
            let run = Array(order[k..<end].reversed())
            order.replaceSubrange(k..<end, with: run)
            k = end
        }
        level -= 1
    }
    return order
}