import XCTest
@testable import JPEG

final class JPEGTests: XCTestCase {
    func testDecodedImageHoldsPixels() {
        let pixels: [[UInt8]] = [[1, 2, 3], [4, 5, 6]]
        let image = DecodedImage(width: 1, height: 2, components: 3,
                                 pixels: pixels, metadata: JPEGMetadata())
        XCTAssertEqual(image.width, 1)
        XCTAssertEqual(image.height, 2)
        XCTAssertEqual(image.components, 3)
        XCTAssertEqual(image.pixels.count, 2)
        XCTAssertEqual(image.pixels[0], [1, 2, 3])
    }

    func testJPEGErrorCarriesRuleAndOffset() {
        let error = JPEGError(rule: "the marker length is past the end",
                              offset: 42, section: "B.2")
        XCTAssertEqual(error.offset, 42)
        XCTAssertEqual(error.section, "B.2")
        XCTAssertTrue(error.description.contains("42"))
        XCTAssertTrue(error.description.contains("B.2"))
    }
}
