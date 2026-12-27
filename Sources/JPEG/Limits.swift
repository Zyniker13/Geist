/// The configurable limits of the JPEG library (ROADMAP M0, M6): the bounds a
/// hostile file must not be able to exhaust. Each limit has a test that a
/// hostile file fails within it.
///
/// The defaults are generous enough for any real image and tight enough to
/// stop a bomb.

/// The library's configurable limits.
public struct JPEGLimits: Sendable, Hashable {
    /// The maximum width in samples (T.81, B.2.2).
    public var maxWidth: Int
    /// The maximum height in samples (T.81, B.2.2).
    public var maxHeight: Int
    /// The maximum total samples (width * height * components).
    public var maxPixels: Int
    /// The maximum number of markers in a file.
    public var maxMarkers: Int
    /// The maximum data length of a single marker segment (T.81, B.1.1.2).
    public var maxMarkerDataLength: Int
    /// The maximum number of scans in a progressive file.
    public var maxScans: Int

    public init(maxWidth: Int = 65535,
                maxHeight: Int = 65535,
                maxPixels: Int = 1_073_741_824,
                maxMarkers: Int = 100_000,
                maxMarkerDataLength: Int = 65533,
                maxScans: Int = 100) {
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.maxPixels = maxPixels
        self.maxMarkers = maxMarkers
        self.maxMarkerDataLength = maxMarkerDataLength
        self.maxScans = maxScans
    }

    /// The default limits.
    public static let `default` = JPEGLimits()
}