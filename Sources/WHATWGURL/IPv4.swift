// IPv4 parsing and serialization, per the URL Standard.
//
// The "IPv4 parser" and "IPv4 number parser" operations, plus the IPv4
// serializer. These are building blocks the M2 host parser calls; each is a
// small, separately tested function.
//
// The parser accepts the number forms the standard allows: four dotted
// decimal octets, plus the leading-zero octal and 0x/0X hex forms the IPv4
// number parser recognizes, and fewer than four parts (padded with leading
// zero octets). The serializer always emits four decimal octets joined by
// ".".

import Foundation

public enum IPv4 {
    /// Parse `input` as an IPv4 address, per the URL Standard's IPv4 parser.
    ///
    /// Returns the 32-bit address, or `nil` when the standard rejects the
    /// input: more than four parts, a non-numeric part, a part (other than
    /// the last) greater than 255, or a last part that overflows the
    /// remaining address bits. Fewer than four parts is a validation error
    /// only — the address is padded with leading zero octets.
    public static func parse(_ input: String) -> Int? {
        // Step 1: strictly split on U+002E (.), keeping empty parts.
        var parts = strictlySplit(input, on: ".")
        // Step 2: a trailing empty part is dropped (unless it is the only part).
        if parts.last == "" && parts.count > 1 {
            parts.removeLast()
        }
        // Step 3: more than four parts is a failure. Fewer than four is a
        // validation error only; the address is padded with leading zeros.
        if parts.count > 4 { return nil }

        // Step 4: parse each part with the IPv4 number parser.
        var numbers: [Int] = []
        for part in parts {
            guard let (value, _) = parseNumber(part) else { return nil }
            numbers.append(value)
        }
        // Step 5: any part other than the last that is > 255 is a failure.
        if numbers.dropLast().contains(where: { $0 > 255 }) { return nil }
        // Step 6: the last part must fit the remaining address bits.
        let last = numbers[numbers.count - 1]
        let limit = 1 << (8 * (5 - numbers.count))
        if last >= limit { return nil }

        // Step 7: fold the parts into a 32-bit address.
        var ipv4 = last
        numbers.removeLast()
        var counter = 0
        for n in numbers {
            ipv4 += n * (1 << (8 * (3 - counter)))
            counter += 1
        }
        return ipv4
    }

    /// Serialize a 32-bit IPv4 address to its dotted-decimal form.
    public static func serialize(_ value: Int) -> String {
        let (a, b, c, d) = octets(value)
        return "\(a).\(b).\(c).\(d)"
    }

    /// The four octets of a 32-bit IPv4 address, most significant first.
    public static func octets(_ value: Int) -> (Int, Int, Int, Int) {
        ((value >> 24) & 0xFF, (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF)
    }

    // MARK: IPv4 number parser

    /// Parse a single part with the URL Standard's IPv4 number parser.
    /// Returns `(value, validationError)` or `nil` on failure.
    static func parseNumber(_ input: String) -> (value: Int, validationError: Bool)? {
        var chars = Array(input)
        guard !chars.isEmpty else { return nil }
        var validationError = false
        var radix = 10
        if chars.count >= 2 && chars[0] == "0" && (chars[1] == "X" || chars[1] == "x") {
            validationError = true
            chars.removeFirst(2)
            radix = 16
        } else if chars.count >= 2 && chars[0] == "0" {
            validationError = true
            chars.removeFirst(1)
            radix = 8
        }
        if chars.isEmpty { return (0, true) }
        // The URL Standard uses arbitrary-precision integers here. We only
        // ever need to distinguish values below 2^32 from values at or above
        // it: the largest limit the caller applies is 2^32 (a single-part
        // address), so any part value >= 2^32 is guaranteed to be rejected.
        // Saturating at 2^32 therefore preserves the accept/reject decision
        // without overflowing a 64-bit Int on inputs like 18446744073709551616.
        let cap = 1 << 32
        var value = 0
        for ch in chars {
            guard let digit = radixDigit(ch, radix: radix) else { return nil }
            if value >= cap { continue }
            value = value * radix + digit
            if value > cap { value = cap }
        }
        return (value, validationError)
    }

    /// The value of `ch` as a digit in `radix`, or `nil` if it is not one.
    private static func radixDigit(_ ch: Character, radix: Int) -> Int? {
        guard let ascii = ch.asciiValue else { return nil }
        let v: Int
        switch ascii {
        case 0x30...0x39: v = Int(ascii) - 0x30
        case 0x41...0x46: v = Int(ascii) - 0x41 + 10
        case 0x61...0x66: v = Int(ascii) - 0x61 + 10
        default: return nil
        }
        return v < radix ? v : nil
    }

    /// Infra's "strictly split": split on the separator, keeping empty parts.
    private static func strictlySplit(_ s: String, on sep: String) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in s {
            if String(ch) == sep {
                out.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        out.append(current)
        return out
    }
}
