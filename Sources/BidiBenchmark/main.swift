// The swift-unicode-bidi benchmark (M6): resolves and reorders 10 MB of
// mixed Latin, Hebrew, Arabic, digits, and brackets, records the throughput,
// and checks that the time grows no more than 2.2x when the input doubles
// from 5 MB to 10 MB.
//
// Run in release mode only:
//   swift build -c release && .build/release/bidi-benchmark
//
// Quick mode (used by scripts/check.sh --quick) runs the 5 MB and 10 MB
// measurements and the growth check, and exits non-zero when the growth
// exceeds 2.2x.

import Foundation
import UnicodeBidi

/// Build a paragraph of `targetScalars` scalars cycling through mixed
/// Latin, Hebrew, Arabic, European digits, and brackets, with embeddings
/// and isolates so the weak, neutral, and explicit rules all run.
func buildMixedText(_ targetScalars: Int) -> String {
    // A repeating pattern: Latin, Hebrew, Arabic, digits, brackets, an
    // embedding, and an isolate — every class the algorithm touches.
    let pattern: [Unicode.Scalar] = [
        "A", "b", "\u{05D0}", "\u{05D1}",       // Latin, Hebrew
        "\u{0628}", "\u{062C}",                 // Arabic
        "0", "1", "2",                           // European digits
        "(", ")", "[", "]",                      // brackets
        "\u{202A}", "x", "\u{202C}",            // LRE ... PDF
        "\u{2066}", "y", "\u{2069}",            // LRI ... PDI
        " ", "!",                               // WS, ON
    ]
    var scalars: [Unicode.Scalar] = []
    scalars.reserveCapacity(targetScalars)
    var i = 0
    while scalars.count < targetScalars {
        scalars.append(pattern[i % pattern.count])
        i += 1
    }
    var text = ""
    text.unicodeScalars.append(contentsOf: scalars)
    return text
}

/// Resolve and reorder `text`, returning the elapsed seconds and a checksum
/// of the result so the work is not optimised away.
func resolveAndReorder(_ text: String, base: Int) -> (seconds: Double, checksum: Int) {
    let t0 = Date()
    let levels = resolveParagraphLevels(of: text, baseLevel: base)
    let order = visualOrder(levels: levels)
    let seconds = Date().timeIntervalSince(t0)
    var checksum = 0
    for level in levels { checksum = checksum &* 31 &+ level }
    for idx in order { checksum = checksum &* 33 &+ Int(idx) }
    return (seconds, checksum)
}

/// One measurement: build the text once, warm up, then take the best of
/// several resolve+reorder runs. The minimum excludes scheduler preemption
/// and first-touch page faults, so the growth ratio reflects the algorithm's
/// true scaling rather than machine noise on a shared runner. Returns the
/// best time and the byte count.
func measure(_ label: String, _ targetScalars: Int, samples: Int = 3) -> (seconds: Double, bytes: Int) {
    let text = buildMixedText(targetScalars)
    let byteCount = text.utf8.count
    let base = paragraphLevel(of: text)?.level ?? 0
    // Warm up: one run so the tables are decoded and the allocator is warm.
    _ = resolveAndReorder(text, base: base)
    var best = Double.greatestFiniteMagnitude
    for _ in 0..<samples {
        let (seconds, _) = resolveAndReorder(text, base: base)
        best = min(best, seconds)
    }
    let mbps = Double(byteCount) / best / 1_000_000
    print(String(format: "%@: %.3f s best of %d for %d scalars (%.1f MB) — %.1f MB/s",
                 label, best, samples, text.unicodeScalars.count,
                 Double(byteCount) / 1_000_000, mbps))
    return (best, byteCount)
}

let quick = CommandLine.arguments.contains("--quick")

if quick {
    // Quick mode: the growth check only (5 MB and 10 MB), no 10 MB repeat.
    let s5 = measure("5MB", 5_000_000)
    let s10 = measure("10MB", 10_000_000)
    let growth = s10.seconds / s5.seconds
    print(String(format: "growth 5MB->10MB: %.2fx (limit 2.2x)", growth))
    if growth > 2.2 {
        FileHandle.standardError.write(Data("benchmark: growth \(String(format: "%.2f", growth))x exceeds 2.2x\n".utf8))
        exit(1)
    }
    exit(0)
}

// Full mode: the 10 MB benchmark plus the growth check, for docs/PERF.md.
let s5 = measure("5MB", 5_000_000)
let s10 = measure("10MB", 10_000_000)
let growth = s10.seconds / s5.seconds
print(String(format: "growth 5MB->10MB: %.2fx (limit 2.2x)", growth))
if growth > 2.2 {
    FileHandle.standardError.write(Data("benchmark: growth \(String(format: "%.2f", growth))x exceeds 2.2x\n".utf8))
    exit(1)
}