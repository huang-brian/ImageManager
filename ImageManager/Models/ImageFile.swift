import Foundation
import AppKit

// MARK: - Date Source

enum DateSource: String, Codable, CaseIterable, Identifiable {
    case metadata    = "EXIF Metadata"
    case directory   = "Directory Path"
    case filename    = "Filename"
    case fileSystem  = "File System"
    case manual      = "Manual"
    case unresolved  = "Unresolved"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .metadata:   return "info.circle"
        case .directory:  return "folder.fill"
        case .filename:   return "character.cursor.ibeam"
        case .fileSystem: return "folder"
        case .manual:     return "hand.point.right"
        case .unresolved: return "questionmark.circle"
        }
    }
}

// MARK: - Date Confidence

enum DateConfidence: Int, Comparable {
    case failed  = 0   // no date found
    case low     = 1   // year-only or year+month
    case medium  = 2   // parsed but format ambiguous
    case high    = 3   // unambiguous parse

    static func < (lhs: DateConfidence, rhs: DateConfidence) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .high:   return "High"
        case .medium: return "Medium"
        case .low:    return "Partial"
        case .failed: return "None"
        }
    }
}

// MARK: - Parsed Date

struct ParsedDate {
    let date: Date
    let confidence: DateConfidence
    let formatDescription: String
    let isPartial: Bool   // year-only or year+month — day is set to 1
}

// MARK: - ImageFile

/// Core model for a single image file found during scanning.
/// Marked as ObservableObject so thumbnail loads trigger SwiftUI updates.
final class ImageFile: ObservableObject, Identifiable, @unchecked Sendable {
    let id = UUID()
    let url: URL
    let filename: String
    let relativePath: String   // relative to the chosen root folder
    let fileExtension: String  // lowercase, no dot

    // ── Date data ──────────────────────────────────────────────
    var metadataDate: Date?           // from EXIF / TIFF / GPS
    var parsedDirectoryDate: ParsedDate?  // from directory structure (YYYY/MMDD)
    var parsedFilenameDate: ParsedDate?   // from filename parser
    var fileBirthDate: Date?          // file-system creation date

    // Resolved by the user's preference or conflict resolution
    var resolvedDate: Date?
    var dateSource: DateSource = .unresolved

    // ── Conflict ───────────────────────────────────────────────
    var hasConflict: Bool = false
    var conflictDaysDifference: Int = 0

    // ── File attributes ────────────────────────────────────────
    var fileSize: Int64 = 0
    var dimensions: CGSize?

    // ── UI state ───────────────────────────────────────────────
    @Published var thumbnail: NSImage?
    var thumbnailLoaded = false
    var isSelected = false

    init(url: URL, relativePath: String) {
        self.url = url
        self.filename = url.lastPathComponent
        self.relativePath = relativePath
        self.fileExtension = url.pathExtension.lowercased()
    }

    // MARK: - Derived helpers

    /// Best available date regardless of which source it came from.
    var effectiveDate: Date? {
        resolvedDate ?? metadataDate ?? parsedFilenameDate?.date ?? fileBirthDate
    }

    var year: Int? {
        effectiveDate.map { Calendar.current.component(.year, from: $0) }
    }

    var month: Int? {
        effectiveDate.map { Calendar.current.component(.month, from: $0) }
    }

    var formattedDate: String {
        guard let date = effectiveDate else { return "Unknown" }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: date)
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    var formattedDimensions: String {
        guard let d = dimensions else { return "" }
        return "\(Int(d.width)) × \(Int(d.height))"
    }
}
