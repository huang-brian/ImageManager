import Foundation
import ImageIO
import AppKit

/// Pulls EXIF/TIFF/GPS dates and generates thumbnails via ImageIO.
/// All methods are static and thread-safe (ImageIO is thread-safe for reads).
struct MetadataExtractor {

    // MARK: - Full metadata extraction

    /// Fills in `metadataDate` and `dimensions` on the given ImageFile.
    /// Safe to call from any thread; does NOT touch the thumbnail.
    static func extract(from file: ImageFile) {
        guard let source = CGImageSourceCreateWithURL(file.url as CFURL, nil) else { return }

        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, options as CFDictionary)
                as? [String: Any]
        else { return }

        // ── Dimensions ───────────────────────────────────────────────────
        let w = props[kCGImagePropertyPixelWidth  as String] as? CGFloat ?? 0
        let h = props[kCGImagePropertyPixelHeight as String] as? CGFloat ?? 0
        if w > 0, h > 0 { file.dimensions = CGSize(width: w, height: h) }

        // ── EXIF (DateTimeOriginal preferred, DateTimeDigitized fallback) ─
        if let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            file.metadataDate =
                exifDate(exif[kCGImagePropertyExifDateTimeOriginal  as String] as? String)
                ?? exifDate(exif[kCGImagePropertyExifDateTimeDigitized as String] as? String)
        }

        // ── TIFF DateTime (fallback for non-EXIF images) ─────────────────
        if file.metadataDate == nil,
           let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            file.metadataDate =
                exifDate(tiff[kCGImagePropertyTIFFDateTime as String] as? String)
        }

        // ── GPS DateStamp (last fallback for some phone photos) ───────────
        if file.metadataDate == nil,
           let gps = props[kCGImagePropertyGPSDictionary as String] as? [String: Any],
           let stamp = gps[kCGImagePropertyGPSDateStamp as String] as? String {
            file.metadataDate = gpsDate(stamp)
        }
    }

    // MARK: - Thumbnail generation

    /// Generates a thumbnail using ImageIO's fast thumbnail path.
    /// This never decodes the full image — works well even on RAW files.
    /// Returns nil if the image cannot be read.
    static func loadThumbnail(
        for file: ImageFile,
        maxDimension: CGFloat = 220
    ) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform:     true,   // respect EXIF orientation
            kCGImageSourceThumbnailMaxPixelSize:            maxDimension,
            kCGImageSourceShouldCacheImmediately:           false
        ]
        guard
            let source = CGImageSourceCreateWithURL(file.url as CFURL, nil),
            let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }

        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width,
                                                      height: cgImage.height))
    }

    // MARK: - Date formatters

    /// EXIF stores dates as "YYYY:MM:DD HH:MM:SS"
    private static func exifDate(_ string: String?) -> Date? {
        guard let s = string, !s.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale     = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: s)
    }

    /// GPS DateStamp is "YYYY:MM:DD"
    private static func gpsDate(_ string: String) -> Date? {
        let f = DateFormatter()
        f.locale     = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd"
        return f.date(from: string)
    }
}
