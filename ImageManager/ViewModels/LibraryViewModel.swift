import Foundation
import SwiftUI
import AppKit

// MARK: - Sort / Filter models

enum SortField: String, CaseIterable, Identifiable {
    case date     = "Date"
    case filename = "Filename"
    case fileSize = "File Size"
    case folder   = "Folder"
    var id: String { rawValue }
}

enum SortOrder: String, CaseIterable, Identifiable {
    case ascending  = "Ascending"
    case descending = "Descending"
    var id: String { rawValue }
}

struct GalleryFilter {
    var years:         Set<Int>     = []
    var months:        Set<Int>     = []
    var dateSourceFilter: DateSource? = nil
    var onlyConflicts: Bool         = false
    var searchText:    String       = ""

    var isActive: Bool {
        !years.isEmpty || !months.isEmpty ||
        dateSourceFilter != nil || onlyConflicts || !searchText.isEmpty
    }
}

// MARK: - LibraryViewModel

@MainActor
final class LibraryViewModel: ObservableObject {

    // ── Published state ────────────────────────────────────────────────
    @Published var rootURL:        URL?       = nil
    @Published var allFiles:       [ImageFile] = []
    @Published var filteredFiles:  [ImageFile] = []

    @Published var isScanning      = false
    @Published var scanProgress    = FileScanner.ScanProgress()

    @Published var sortField:  SortField  = .date
    @Published var sortOrder:  SortOrder  = .ascending
    @Published var filter      = GalleryFilter()

    @Published var useFilenameDate        = false
    @Published var conflictThresholdDays  = 7

    @Published var availableYears:  [Int] = []
    @Published var availableMonths: [Int] = []

    // ── Selection ──────────────────────────────────────────────────────
    @Published var selectedIDs: Set<UUID> = []

    var selectedFiles: [ImageFile] { allFiles.filter { selectedIDs.contains($0.id) } }
    var conflictCount: Int         { allFiles.filter { $0.hasConflict }.count }

    // ── Internals ──────────────────────────────────────────────────────
    private var scanTask:        Task<Void, Never>?
    private let scanner          = FileScanner()
    private let thumbnailQueue   = DispatchQueue(label: "app.thumbnails",
                                                  qos: .userInitiated,
                                                  attributes: .concurrent)

    // MARK: - Folder selection

    func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles       = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose the root folder containing your image archive"
        panel.prompt  = "Select Folder"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        rootURL = url
        Task { await rescan() }
    }

    // MARK: - Scanning

    func rescan() async {
        guard let root = rootURL else { return }

        scanTask?.cancel()
        scanTask = nil
        allFiles      = []
        filteredFiles = []
        selectedIDs   = []
        isScanning    = true

        scanTask = Task {
            do {
                try await scanner.scan(
                    rootURL: root,
                    onProgress: { [weak self] progress in
                        Task { @MainActor [weak self] in
                            self?.scanProgress = progress
                        }
                    },
                    onBatch: { [weak self] batch in
                        Task { @MainActor [weak self] in
                            self?.ingestBatch(batch)
                        }
                    }
                )
            } catch {
                print("[FileScanner] Error: \(error.localizedDescription)")
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isScanning = false
                self.refreshAvailableYears()
                self.applyFiltersAndSort()
            }
        }
    }

    // MARK: - Batch ingestion

    private func ingestBatch(_ batch: [ImageFile]) {
        for file in batch {
            MetadataExtractor.extract(from: file)
            file.parsedFilenameDate = DateParser.parse(filename: file.filename)
            applyDateResolution(to: file)
            checkConflict(for: file)
        }

        allFiles.append(contentsOf: batch)
        applyFiltersAndSort()

        // Kick off thumbnail loads off the main thread
        for file in batch {
            enqueueThumbnail(for: file)
        }
    }

    // MARK: - Date resolution

    /// Sets resolvedDate + dateSource according to current useFilenameDate preference.
    func applyDateResolution(to file: ImageFile) {
        guard file.dateSource != .manual else { return }   // keep manual overrides

        if useFilenameDate {
            if let pd = file.parsedFilenameDate {
                file.resolvedDate = pd.date
                file.dateSource   = .filename
            } else if let md = file.metadataDate {
                file.resolvedDate = md
                file.dateSource   = .metadata
            } else if let bd = file.fileBirthDate {
                file.resolvedDate = bd
                file.dateSource   = .fileSystem
            } else {
                file.resolvedDate = nil
                file.dateSource   = .unresolved
            }
        } else {
            if let md = file.metadataDate {
                file.resolvedDate = md
                file.dateSource   = .metadata
            } else if let pd = file.parsedFilenameDate {
                file.resolvedDate = pd.date
                file.dateSource   = .filename
            } else if let bd = file.fileBirthDate {
                file.resolvedDate = bd
                file.dateSource   = .fileSystem
            } else {
                file.resolvedDate = nil
                file.dateSource   = .unresolved
            }
        }
    }

    func toggleDateSource() {
        useFilenameDate.toggle()
        for file in allFiles where file.dateSource != .manual {
            applyDateResolution(to: file)
            checkConflict(for: file)
        }
        applyFiltersAndSort()
    }

    func setManualDate(_ date: Date, for file: ImageFile) {
        file.resolvedDate = date
        file.dateSource   = .manual
        file.hasConflict  = false
        file.conflictDaysDifference = 0
        applyFiltersAndSort()
    }

    func resolveConflict(_ file: ImageFile, using source: DateSource) {
        switch source {
        case .metadata:   file.resolvedDate = file.metadataDate
        case .filename:   file.resolvedDate = file.parsedFilenameDate?.date
        case .fileSystem: file.resolvedDate = file.fileBirthDate
        default: break
        }
        file.dateSource  = source
        file.hasConflict = false
        file.conflictDaysDifference = 0
        applyFiltersAndSort()
    }

    func bulkResolveConflicts(using source: DateSource) {
        for file in allFiles where file.hasConflict {
            resolveConflict(file, using: source)
        }
    }

    // MARK: - Conflict detection

    private func checkConflict(for file: ImageFile) {
        let (has, days) = DateParser.detectConflict(
            metadataDate: file.metadataDate,
            parsedDate:   file.parsedFilenameDate,
            thresholdDays: conflictThresholdDays
        )
        file.hasConflict             = has
        file.conflictDaysDifference  = days
    }

    // MARK: - Thumbnail loading

    private func enqueueThumbnail(for file: ImageFile) {
        guard !file.thumbnailLoaded else { return }
        thumbnailQueue.async { [weak file] in
            guard let file = file else { return }
            let img = MetadataExtractor.loadThumbnail(for: file)
            DispatchQueue.main.async {
                file.thumbnail     = img
                file.thumbnailLoaded = true
            }
        }
    }

    // MARK: - Filter & sort

    func applyFiltersAndSort() {
        var result = allFiles

        if !filter.years.isEmpty {
            result = result.filter { $0.year.map { filter.years.contains($0) } ?? false }
        }
        if !filter.months.isEmpty {
            result = result.filter { $0.month.map { filter.months.contains($0) } ?? false }
        }
        if let src = filter.dateSourceFilter {
            result = result.filter { $0.dateSource == src }
        }
        if filter.onlyConflicts {
            result = result.filter { $0.hasConflict }
        }
        if !filter.searchText.isEmpty {
            result = result.filter {
                $0.filename.localizedCaseInsensitiveContains(filter.searchText) ||
                $0.relativePath.localizedCaseInsensitiveContains(filter.searchText)
            }
        }

        result.sort { a, b in
            let cmp: ComparisonResult
            switch sortField {
            case .date:
                let aD = a.effectiveDate ?? .distantPast
                let bD = b.effectiveDate ?? .distantPast
                cmp = aD.compare(bD)
            case .filename:
                cmp = a.filename.localizedCompare(b.filename)
            case .fileSize:
                cmp = a.fileSize < b.fileSize ? .orderedAscending :
                      a.fileSize > b.fileSize ? .orderedDescending : .orderedSame
            case .folder:
                cmp = a.relativePath.localizedCompare(b.relativePath)
            }
            return sortOrder == .ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }

        filteredFiles = result
    }

    private func refreshAvailableYears() {
        let years = Set(allFiles.compactMap { $0.year })
        availableYears  = years.sorted(by: >)
        let months = Set(allFiles.compactMap { $0.month })
        availableMonths = months.sorted()
    }

    // MARK: - Selection

    func selectAll()                    { selectedIDs = Set(filteredFiles.map { $0.id }) }
    func deselectAll()                  { selectedIDs = [] }
    func toggleSelection(_ file: ImageFile) {
        if selectedIDs.contains(file.id) { selectedIDs.remove(file.id) }
        else                             { selectedIDs.insert(file.id) }
    }
}
