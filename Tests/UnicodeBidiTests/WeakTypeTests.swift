// M3 unit tests: the weak-type rules (W1 to W7), checked against
// hand-computed cases from UAX #9's rule statements.

import XCTest
@testable import UnicodeBidi

final class WeakTypeTests: XCTestCase {
    /// W1: a non-spacing mark takes the type of the character before it; at
    /// the sequence start it takes sos; after an isolate control it takes ON.
    func testW1NonSpacingMark() {
        // L NSM: the NSM takes L.
        var r = resolveWeakTypes([.leftToRight, .nonSpacingMark], sos: .leftToRight, eos: .leftToRight)
        XCTAssertEqual(r[1], .leftToRight)
        // R NSM at sequence start (sos = R): the NSM takes R.
        r = resolveWeakTypes([.nonSpacingMark, .rightToLeft], sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[0], .rightToLeft)
        // LRI NSM: the NSM takes ON (it belongs to the isolate).
        r = resolveWeakTypes([.leftToRightIsolate, .nonSpacingMark], sos: .leftToRight, eos: .leftToRight)
        XCTAssertEqual(r[1], .otherNeutral)
    }

    /// W2: an European number after an Arabic letter becomes an Arabic number.
    func testW2EuropeanNumberAfterArabicLetter() {
        // AL EN: the EN becomes AN (AL is the last strong type).
        var r = resolveWeakTypes([.arabicLetter, .europeanNumber], sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[1], .arabicNumber)
        // L EN: W2 leaves the EN (the last strong is L, not AL), then W7
        // turns it into L (the last strong among L/R is L).
        r = resolveWeakTypes([.leftToRight, .europeanNumber], sos: .leftToRight, eos: .leftToRight)
        XCTAssertEqual(r[1], .leftToRight)
    }

    /// W3: an Arabic letter takes the right-to-left type.
    func testW3ArabicLetterBecomesRightToLeft() {
        let r = resolveWeakTypes([.arabicLetter], sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[0], .rightToLeft)
    }

    /// W4: a single ES between two ENs becomes EN; a single CS between two
    /// numbers of the same type takes that type. (sos/eos R, so W7 does not
    /// turn the resulting ENs into L afterwards.)
    func testW4Separators() {
        // EN ES EN: the ES becomes EN.
        var r = resolveWeakTypes([.europeanNumber, .europeanNumberSeparator, .europeanNumber],
                                 sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[1], .europeanNumber)
        // EN CS EN: the CS becomes EN.
        r = resolveWeakTypes([.europeanNumber, .commaSeparator, .europeanNumber],
                             sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[1], .europeanNumber)
        // AN CS AN: the CS becomes AN.
        r = resolveWeakTypes([.arabicNumber, .commaSeparator, .arabicNumber],
                             sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[1], .arabicNumber)
        // EN CS AN: the numbers differ, so the CS stays CS through W4, then
        // W6 turns it into ON.
        r = resolveWeakTypes([.europeanNumber, .commaSeparator, .arabicNumber],
                             sos: .leftToRight, eos: .rightToLeft)
        XCTAssertEqual(r[1], .otherNeutral)
    }

    /// W5: a run of ET adjacent to an EN becomes EN. (sos/eos R, so W7 does
    /// not turn the resulting ENs into L afterwards.)
    func testW5Endpoints() {
        // EN ET ET: the ETs become EN (adjacent to EN on the left).
        var r = resolveWeakTypes([.europeanNumber, .endpoint, .endpoint],
                                 sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[1], .europeanNumber)
        XCTAssertEqual(r[2], .europeanNumber)
        // ET EN: the ET becomes EN (adjacent to EN on the right).
        r = resolveWeakTypes([.endpoint, .europeanNumber], sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[0], .europeanNumber)
        // ET with no adjacent EN: stays ET (then W6 turns it into ON).
        r = resolveWeakTypes([.endpoint], sos: .leftToRight, eos: .leftToRight)
        XCTAssertEqual(r[0], .otherNeutral)
    }

    /// W6: the remaining ES/ET/CS become ON.
    func testW6RemainingSeparators() {
        // A lone ES (no adjacent ENs) becomes ON.
        let r = resolveWeakTypes([.europeanNumberSeparator], sos: .leftToRight, eos: .leftToRight)
        XCTAssertEqual(r[0], .otherNeutral)
    }

    /// W7: an European number after an L becomes L.
    func testW7EuropeanNumberAfterL() {
        // L EN: with sos L, the EN becomes L.
        var r = resolveWeakTypes([.leftToRight, .europeanNumber], sos: .leftToRight, eos: .leftToRight)
        XCTAssertEqual(r[1], .leftToRight)
        // R EN: the EN stays EN (W7 only fires after an L).
        r = resolveWeakTypes([.rightToLeft, .europeanNumber], sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[1], .europeanNumber)
    }

    /// The rules compose: AL EN ES EN ET EN, sos/eos R. W2 turns every EN
    /// into AN (the strong type stays AL across the ES and the ET, because
    /// neither is a strong type), W3 turns the AL into R, the ET then has no
    /// EN neighbour so W5 leaves it and W6 turns it and the ES into ON, and
    /// W7 finds no EN left.
    func testRulesCompose() {
        let input: [BidiClass] = [.arabicLetter, .europeanNumber, .europeanNumberSeparator,
                                  .europeanNumber, .endpoint, .europeanNumber]
        let r = resolveWeakTypes(input, sos: .rightToLeft, eos: .rightToLeft)
        XCTAssertEqual(r[0], .rightToLeft)   // W3: AL -> R
        XCTAssertEqual(r[1], .arabicNumber)  // W2: EN after AL -> AN
        XCTAssertEqual(r[2], .otherNeutral)  // W6: ES with no EN pair -> ON
        XCTAssertEqual(r[3], .arabicNumber)  // W2: EN after AL (ES is not strong) -> AN
        XCTAssertEqual(r[4], .otherNeutral)  // W6: ET lost its EN neighbour -> ON
        XCTAssertEqual(r[5], .arabicNumber)  // W2: EN after AL (ET is not strong) -> AN
    }
}