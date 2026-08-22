import Foundation

// MARK: - Folder Structure

enum FolderStructure: String, CaseIterable, Identifiable {
    case flat         = "Single Folder (flat)"
    case byYear       = "Organized by Year"
    case byYearMonth  = "Organized by Year / Month"
    case mirrorSource = "Mirror Source Structure"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .flat:         return "All files go into one folder."
        case .byYear:       return "Files placed in destination/YYYY/ subfolders."
        case .byYearMonth:  return "Files placed in destination/YYYY/MM/ subfolders."
        case .mirrorSource: return "Replicates the original subfolder structure."
        }
    }
}

// MARK: - Rename Strategy

enum RenameStrategy: String, CaseIterable, Identifiable {
    case keepOriginal   = "Keep Original Names"
    case sequential     = "Sequential  (0001, 0002 …)"
    case dateBased      = "Date-Based  (YYYYMMDD, etc.)"
    case dateSequential = "Date + Sequential  (YYYYMMDD_0001, …)"

    var id: String { rawValue }
}

// MARK: - Date Rename Format

enum DateRenameFormat: String, CaseIterable, Identifiable {
    case YYYYMMDD             = "YYYYMMDD"
    case YYMMDD               = "YYMMDD"
    case YYYYdashMMdashDD     = "YYYY-MM-DD"
    case YYYYdashMMdashDD_HMS = "YYYY-MM-DD_HHmmss"

    var id: String { rawValue }

    func format(date: Date) -> String {
        let cal   = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let y4    = String(format: "%04d", comps.year  ?? 0)
        let y2    = String(format: "%02d", (comps.year ?? 0) % 100)
        let mm    = String(format: "%02d", comps.month  ?? 0)
        let dd    = String(format: "%02d", comps.day    ?? 0)
        let hh    = String(format: "%02d", comps.hour   ?? 0)
        let mi    = String(format: "%02d", comps.minute ?? 0)
        let ss    = String(format: "%02d", comps.second ?? 0)

        switch self {
        case .YYYYMMDD:             return "\(y4)\(mm)\(dd)"
        case .YYMMDD:               return "\(y2)\(mm)\(dd)"
        case .YYYYdashMMdashDD:     return "\(y4)-\(mm)-\(dd)"
        case .YYYYdashMMdashDD_HMS: return "\(y4)-\(mm)-\(dd)_\(hh)\(mi)\(ss)"
        }
    }
}

// MARK: - Conflict Resolution

enum ConflictResolution: String, CaseIterable, Identifiable {
    case skip       = "Skip new copy (keep existing file)"
    case overwrite  = "Overwrite"
    case autoRename = "Add suffix to new copy (_1, _2, …)"

    var id: String { rawValue }
}

// MARK: - CopyConfig

struct CopyConfig {
    var destinationURL: URL?
    var folderStructure: FolderStructure       = .byYear
    var renameStrategy: RenameStrategy         = .keepOriginal
    var dateFormat: DateRenameFormat           = .YYYYMMDD
    var sequentialStart: Int                   = 1
    var sequentialPadding: Int                 = 4
    var conflictResolution: ConflictResolution = .autoRename

    var isValid: Bool { destinationURL != nil }
}

// MARK: - ExportListConfig

struct ExportListConfig {
    enum PathStyle: String, CaseIterable, Identifiable {
        case filenameOnly = "Filename Only"
        case relativePath = "Relative Path"
        case fullPath     = "Full Absolute Path"
        var id: String { rawValue }
    }

    enum Format: String, CaseIterable, Identifiable {
        case plainText = "Plain Text  (.txt)"
        case csv       = "CSV with Metadata  (.csv)"
        var id: String { rawValue }
    }

    var pathStyle: PathStyle     = .relativePath
    var format: Format           = .plainText
    var includeMetadata: Bool    = false
    var useCurrentFilter: Bool   = true
}
