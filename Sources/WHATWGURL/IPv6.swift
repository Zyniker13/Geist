// IPv6 parsing and serialization, per the URL Standard.
//
// The "IPv6 parser" and "IPv6 serializer" operations. These are building
// blocks the M2 host parser calls; each is a small, separately tested
// function.
//
// An IPv6 address is eight 16-bit pieces. The parser accepts the full
// grammar including "::" compression, embedded IPv4, and the leading-zero
// validation error. The serializer emits the shortest lowercase form with a
// single "::" for the longest run of zero pieces (two or more).

import Foundation

public enum IPv6 {
    /// An IPv6 address: eight 16-bit pieces.
    public struct Address: Equatable, Hashable {
        public var pieces: [UInt16]
        public init(_ pieces: [UInt16]) {
            precondition(pieces.count == 8)
            self.pieces = pieces
        }
    }

    /// Parse `input` as an IPv6 address, per the URL Standard's IPv6 parser.
    /// Returns the address, or `nil` on failure.
    public static func parse(_ input: String) -> Address? {
        let chars = Array(input)
        var address = [UInt16](repeating: 0, count: 8)
        var pieceIndex = 0
        var compress: Int? = nil
        var pointer = 0

        // If the input starts with "::", consume it.
        if pointer < chars.count, chars[pointer] == ":", pointer + 1 < chars.count, chars[pointer + 1] == ":" {
            pointer += 2
            pieceIndex = 1
            compress = 1
        }

        func current() -> Character? {
            pointer < chars.count ? chars[pointer] : nil
        }

        while let c = current() {
            if pieceIndex == 8 { return nil }

            if c == ":" {
                if compress != nil { return nil }
                pointer += 1
                pieceIndex += 1
                compress = pieceIndex
                continue
            }

            var value = 0
            var length = 0
            while length < 4, let d = current(), d.isHexDigit {
                value = value * 16 + d.hexValue
                pointer += 1
                length += 1
            }

            if let c2 = current(), c2 == "." {
                // Embedded IPv4.
                if length == 0 { return nil }
                pointer -= length
                if pieceIndex > 6 { return nil }
                guard let (lo, hi) = parseEmbeddedIPv4(chars, from: pointer) else { return nil }
                address[pieceIndex] = lo
                address[pieceIndex + 1] = hi
                pieceIndex += 2
                pointer = chars.count // force the loop to end
                if pointer < chars.count { return nil }
                break
            } else if let c2 = current(), c2 == ":" {
                pointer += 1
                if pointer >= chars.count { return nil }
            } else if current() != nil {
                // c is neither ".", nor ":", nor EOF: invalid.
                return nil
            }
            // (EOF here is fine: fall through and record the piece.)

            address[pieceIndex] = UInt16(value)
            pieceIndex += 1
        }

        if let compress {
            let swaps = pieceIndex - compress
            var pi = 7
            var s = swaps
            while pi != 0 && s > 0 {
                address.swapAt(pi, compress + s - 1)
                pi -= 1
                s -= 1
            }
        } else if pieceIndex != 8 {
            return nil
        }

        return Address(address)
    }

    /// Serialize an IPv6 address to its shortest lowercase form.
    public static func serialize(_ address: Address) -> String {
        let compress = compressedPieceIndex(address.pieces)
        var output = ""
        var ignore0 = false
        for (i, piece) in address.pieces.enumerated() {
            if ignore0 && piece == 0 { continue }
            if ignore0 { ignore0 = false }
            if compress == i {
                output += (i == 0) ? "::" : ":"
                ignore0 = true
                continue
            }
            output += String(piece, radix: 16)
            if i < 7 { output += ":" }
        }
        return output
    }

    /// Find the index of the longest run of zero pieces (length >= 2), or
    /// `nil` if there is no such run.
    private static func compressedPieceIndex(_ pieces: [UInt16]) -> Int? {
        var longestIndex: Int? = nil
        var longestSize = 1
        var foundIndex: Int? = nil
        var foundSize = 0
        for (i, piece) in pieces.enumerated() {
            if piece != 0 {
                if foundSize > longestSize {
                    longestIndex = foundIndex
                    longestSize = foundSize
                }
                foundIndex = nil
                foundSize = 0
            } else {
                if foundIndex == nil { foundIndex = i }
                foundSize += 1
            }
        }
        if foundSize > longestSize {
            longestIndex = foundIndex
        }
        return longestIndex
    }

    // MARK: embedded IPv4

    /// Parse the four decimal octets of an embedded IPv4 address starting at
    /// `start` in `chars`. Returns the two 16-bit pieces, or `nil`.
    private static func parseEmbeddedIPv4(_ chars: [Character], from start: Int) -> (UInt16, UInt16)? {
        var pointer = start
        var numbersSeen = 0
        var pieceA: UInt16 = 0
        var pieceB: UInt16 = 0
        func cur() -> Character? { pointer < chars.count ? chars[pointer] : nil }

        while let c = cur() {
            var ipv4Piece: Int? = nil
            if numbersSeen > 0 {
                if c == "." && numbersSeen < 4 {
                    pointer += 1
                } else {
                    return nil
                }
            }
            guard let d = cur(), d.isASCII, d.isNumber else { return nil }
            while let dc = cur(), dc.isASCII, dc.isNumber {
                let number = Int(dc.asciiValue! - 0x30)
                if ipv4Piece == nil {
                    ipv4Piece = number
                } else if ipv4Piece == 0 {
                    return nil
                } else {
                    ipv4Piece = ipv4Piece! * 10 + number
                }
                if ipv4Piece! > 255 { return nil }
                pointer += 1
            }
            // Fold the octet into the current 16-bit piece.
            if numbersSeen < 2 {
                pieceA = pieceA * 0x100 + UInt16(ipv4Piece!)
            } else {
                pieceB = pieceB * 0x100 + UInt16(ipv4Piece!)
            }
            numbersSeen += 1
        }
        guard numbersSeen == 4 else { return nil }
        return (pieceA, pieceB)
    }
}

// MARK: ASCII helpers

private extension Character {
    var isASCIIDigit: Bool {
        guard let a = asciiValue else { return false }
        return a >= 0x30 && a <= 0x39
    }
    var isHexDigit: Bool {
        guard let a = asciiValue else { return false }
        return (a >= 0x30 && a <= 0x39)
            || (a >= 0x41 && a <= 0x46)
            || (a >= 0x61 && a <= 0x66)
    }
    var hexValue: Int {
        let a = asciiValue!
        switch a {
        case 0x30...0x39: return Int(a) - 0x30
        case 0x41...0x46: return Int(a) - 0x41 + 10
        case 0x61...0x66: return Int(a) - 0x61 + 10
        default: return 0
        }
    }
}
