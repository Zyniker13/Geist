/// swift-jpeg: JPEG decoding and encoding as ITU-T T.81 defines them.
///
/// The library is dependency-free (the Swift standard library and Foundation
/// only) and platform-portable (macOS, iOS, and Linux). The specifications it
/// implements are named in `docs/SPEC.md`; the rules are cited by section and
/// annex number in comments.

/// A decoded JPEG image: its geometry, its component layout, and its pixels.
///
/// The pixels are plain 8-bit samples in the image's own color space (grayscale,
/// RGB, or CMYK), one row per line, `width * componentsPerPixel` bytes each.
/// The library applies no color management: the density, orientation, ICC
/// profile, and comments are returned as metadata, never applied to the pixels.
public struct DecodedImage: Sendable {
    /// The image's width in samples.
    public let width: Int
    /// The image's height in samples.
    public let height: Int
    /// The number of components (1 grayscale, 3 RGB, 4 CMYK).
    public let components: Int
    /// The pixel data: `height` rows of `width * components` bytes.
    public let pixels: [[UInt8]]
    /// The image's metadata, read from the file and returned unapplied.
    public let metadata: JPEGMetadata

    public init(width: Int, height: Int, components: Int, pixels: [[UInt8]],
                metadata: JPEGMetadata) {
        self.width = width
        self.height = height
self.components = components
        self.pixels = pixels
        self.metadata = metadata
    }
}

/// A decoded 12-bit JPEG image: the same geometry as `DecodedImage` but with
/// 12-bit samples (0...4095), for frames whose SOF declares a 12-bit precision.
/// The pixels are `height` rows of `width * components` 16-bit values holding
/// the 12-bit samples.
public struct DecodedImage12: Sendable {
    /// The image's width in samples.
    public let width: Int
    /// The image's height in samples.
    public let height: Int
    /// The number of components (1 grayscale, 3 RGB, 4 CMYK).
    public let components: Int
    /// The pixel data: `height` rows of `width * components` 12-bit samples.
    public let pixels: [[UInt16]]
    /// The image's metadata, read from the file and returned unapplied.
    public let metadata: JPEGMetadata

    public init(width: Int, height: Int, components: Int, pixels: [[UInt16]],
                metadata: JPEGMetadata) {
        self.width = width
        self.height = height
        self.components = components
        self.pixels = pixels
        self.metadata = metadata
    }
}

/// The metadata a JPEG file carries, read and returned without applying it.
public struct JPEGMetadata: Sendable {
    /// The horizontal pixel density, or nil when the file carries none.
    public let densityX: Int?
    /// The vertical pixel density, or nil when the file carries none.
    public let densityY: Int?
    /// The unit of the density: 0 aspect ratio, 1 pixels per inch,
    /// 2 pixels per centimeter (JFIF §1.02, or nil when absent).
    public let densityUnit: UInt8?
    /// The EXIF orientation (1 through 8), or nil when the file carries none.
    public let orientation: UInt16?
    /// The ICC profile chunks joined, in file order, or nil when absent.
    public let iccProfile: [UInt8]?
    /// The comment chunks joined, in file order, or nil when absent.
    public let comments: [UInt8]?

    public init(densityX: Int? = nil, densityY: Int? = nil,
                densityUnit: UInt8? = nil, orientation: UInt16? = nil,
                iccProfile: [UInt8]? = nil, comments: [UInt8]? = nil) {
        self.densityX = densityX
        self.densityY = densityY
        self.densityUnit = densityUnit
        self.orientation = orientation
        self.iccProfile = iccProfile
        self.comments = comments
    }
}

/// The errors of the JPEG library: malformed input is always an error with the
/// byte offset and the rule it breaks, never a crash or a hang.
public struct JPEGError: Error, CustomStringConvertible, Hashable {
    /// The rule the input breaks, in this library's own words, citing the
    /// specification section or annex.
    public let rule: String
    /// The byte offset in the input where the problem was found, or nil when
    /// the problem is not tied to a position.
    public let offset: Int?
    /// The section or annex of the specification the rule comes from.
    public let section: String

    public init(rule: String, offset: Int? = nil, section: String) {
        self.rule = rule
        self.offset = offset
        self.section = section
    }

    public var description: String {
        if let offset {
            return "JPEG error at byte \(offset) (§\(section)): \(rule)"
        }
        return "JPEG error (§\(section)): \(rule)"
    }
}