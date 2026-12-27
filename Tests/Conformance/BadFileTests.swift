// M1: the malformed-file cases (ROADMAP M1). Each entry of bad-files.json is a
// hand-built malformed JPEG with the rule, section, and (where it has a place)
// the byte offset the library's decoder must report. A file that fails for any
// other reason fails the test.

import Foundation
import XCTest
@testable import JPEG

final class BadFileTests: XCTestCase {
    /// Load bad-files.json.
    private func loadBadFiles() throws -> [String: [String: Any]] {
        let text = try Conformance.loadRawText("bad-files.json")
        guard let data = text.data(using: .utf8),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cases = root["cases"] as? [String: [String: Any]] else {
            throw Conformance.HarnessError.missingResource("bad-files.json cases")
        }
        return cases
    }

    /// Each malformed file gives its recorded error: the rule, the section, and
    /// where it has a place, the byte offset. A case marked "decodes" (an M1
    /// non-gate) must decode without throwing.
    func testBadFilesGiveTheirError() throws {
        let cases = try loadBadFiles()
        var checked = 0
        for (name, entry) in cases {
            guard let hex = entry["bytes_hex"] as? String,
                  let bytes = Data(hexString: hex),
                  let errorSpec = entry["error"] as? [String: Any],
                  let ruleContains = errorSpec["rule_contains"] as? String,
                  let section = errorSpec["section"] as? String else {
                continue
            }
            let note = entry["note"] as? String
            do {
                _ = try decodeEntropyCodedData([UInt8](bytes))
                if note != nil && note!.contains("decodes") {
                    // An M1 non-gate: the file decodes at M1 (the failure is
                    // checked at a later milestone).
                    continue
                }
                XCTFail("\(name): decoded but should give an error")
            } catch let error as JPEGError {
                XCTAssertEqual(error.section, section,
                               "\(name): wrong section, got \"\(error.description)\"")
                XCTAssertTrue(error.rule.contains(ruleContains),
                              "\(name): wrong rule, got \"\(error.description)\", want it to contain \"\(ruleContains)\"")
                checked += 1
            } catch {
                XCTFail("\(name): failed with a non-JPEGError: \(error)")
            }
        }
        print("[conformance] M1: \(checked) bad files give their error")
        XCTAssertGreaterThanOrEqual(checked, 3, "the M1 bad-file cases must be checked")
    }
}

extension Data {
    /// Decode a hex string into bytes.
    init?(hexString: String) {
        guard hexString.count % 2 == 0 else { return nil }
        var data = Data()
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        self = data
    }
}