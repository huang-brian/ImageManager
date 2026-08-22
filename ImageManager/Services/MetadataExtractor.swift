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

    /// Generates a high-quality thumbnail using ImageIO.
    /// Forces creation from the full image (not the embedded 160px EXIF thumb)
    /// so grid cells are crisp on Retina. Respects EXIF orientation.
    static func loadThumbnail(
        for file: ImageFile,
        maxDimension: CGFloat = 1024
    ) -> NSImage? {
        // Retina-aware: cell 148pt → 296px @2x, 444px @3x. Use 1024pt budget
        // so inspector preview (180pt) and grid are both sharp, with headroom.
        let scale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0
        let pixelSize = maxDimension * scale

        // CRITICAL: Use Always (not IfAbsent) — otherwise ImageIO returns the
        // embedded 160×120 EXIF thumbnail which looks blurry when scaled to 148pt.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform:   true,
            kCGImageSourceThumbnailMaxPixelSize:          pixelSize,
            kCGImageSourceShouldCacheImmediately:         true
        ]
        guard
            let source = CGImageSourceCreateWithURL(file.url as CFURL, nil),
            let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }

        // NSImage size is in points. Divide pixels by scale so SwiftUI renders
        // at the correct Retina DPI instead of treating 1024px as 1024pt and
        // downscaling with a blurry filter.
        let pointSize = NSSize(width: CGFloat(cgImage.width) / scale,
                               height: CGFloat(cgImage.height) / scale)
        let nsImage = NSImage(cgImage: cgImage, size: pointSize)
        nsImage.isTemplate = false
        return nsImage
    }

    /// Loads the full-resolution image for the viewer. Returns nil on failure.
    /// Uses ImageIO which respects orientation and handles RAW.
    static func loadFullImage(for file: ImageFile) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(file.url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            // Fallback to NSImage
            return NSImage(contentsOf: file.url)
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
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
