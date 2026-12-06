import XCTest
import WHATWGURL
final class ProbeTests: XCTestCase {
    func testProbe() {
        let u = WebAddress("ssh://example.com/foo/bar.git", base: WebAddress("http://example.org/"))
        print("ssh:", u?.href ?? "nil")
        print("host:", u?.host ?? "nil")
        let u2 = WebAddress("foo:/bar.com/", base: WebAddress("http://example.org/foo/bar"))
        print("foo:", u2?.href ?? "nil")
        let u3 = WebAddress("foo://///////", base: WebAddress("http://example.org/foo/bar"))
        print("slashrun:", u3?.href ?? "nil")
        print("pathname:", u3?.pathname ?? "nil")
        let u4 = WebAddress("tel:1234567890", base: WebAddress("http://example.org/foo/bar"))
        print("tel:", u4?.href ?? "nil")
        let u5 = WebAddress("foo://", base: WebAddress("http://example.org/foo/bar"))
        print("foo-empty:", u5?.href ?? "nil")
        print("pathname:", u5?.pathname ?? "nil")
    }
}
