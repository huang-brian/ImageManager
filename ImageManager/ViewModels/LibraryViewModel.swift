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

    // ── Selection + Focus (Browse vs Select mode) ──────────────────────
    @Published var selectedIDs: Set<UUID> = []
    @Published var focusedID: UUID? = nil
    @Published var isSelectMode: Bool = false
    /// Anchor for Shift+Click range selection (in filteredFiles order)
    @Published var lastAnchorID: UUID? = nil
    /// File to show in the full-size viewer (double-click)
    @Published var viewerFile: ImageFile? = nil
    /// Flag to focus search field (Cmd+F)
    @Published var focusSearch: Bool = false

    var selectedFiles: [ImageFile] { allFiles.filter { selectedIDs.contains($0.id) } }
    var focusedFile: ImageFile? { allFiles.first { $0.id == focusedID } }
    var conflictCount: Int         { allFiles.filter { $0.hasConflict }.count }

    // ── Internals ──────────────────────────────────────────────────────
    private var scanTask:        Task<Void, Never>?
    private let scanner          = FileScanner()
    private let thumbnailQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "app.thumbnails"
        q.qualityOfService = .userInitiated
        q.maxConcurrentOperationCount = 6
        return q
    }()
    private var thumbnailLoading = Set<UUID>()
    private var hasRestoredSession = false

    // MARK: - Session restore (off main thread, self-healing)

    func restoreSessionIfNeeded() {
        guard !hasRestoredSession else { return }
        hasRestoredSession = true
        // Resolve on a background task so a stale foreign bookmark
        // (e.g. /Users/brian/... from an ad-hoc zip) never blocks the UI.
        Task.detached(priority: .utility) {
            guard let url = SessionStore.resolveBookmark() else { return }
            await MainActor.run {
                self.rootURL = url
                Task { await self.rescan() }
            }
        }
    }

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
        SessionStore.saveBookmark(for: url)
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
        focusedID     = nil
        lastAnchorID  = nil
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
            file.parsedDirectoryDate = DateParser.parseDirectory(relativePath: file.relativePath)
            file.parsedFilenameDate = DateParser.parse(filename: file.filename)
            applyDateResolution(to: file)
            checkConflict(for: file)
        }

        allFiles.append(contentsOf: batch)
        applyFiltersAndSort()
        // Thumbnails are now loaded lazily on demand (visible cells only)
        // via requestThumbnail(for:) from ThumbnailView.onAppear, not eagerly here.
    }

    // MARK: - Date resolution

    /// Sets resolvedDate + dateSource according to current useFilenameDate preference.
    /// Directory dates take highest priority for auto sources (when present).
    func applyDateResolution(to file: ImageFile) {
        guard file.dateSource != .manual else { return }   // keep manual overrides

        // Directory dates always take priority when present (highest confidence for this structure)
        if let dd = file.parsedDirectoryDate {
            file.resolvedDate = dd.date
            file.dateSource   = .directory
            return
        }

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
        case .directory:  file.resolvedDate = file.parsedDirectoryDate?.date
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
        let parsedDate = file.parsedDirectoryDate ?? file.parsedFilenameDate
        let (has, days) = DateParser.detectConflict(
            metadataDate: file.metadataDate,
            parsedDate:   parsedDate,
            thresholdDays: conflictThresholdDays
        )
        file.hasConflict             = has
        file.conflictDaysDifference  = days
    }

    // MARK: - Thumbnail loading (lazy, prioritized)

    /// Called from ThumbnailView.onAppear — deduplicates and throttles.
    func requestThumbnail(for file: ImageFile) {
        guard !file.thumbnailLoaded else { return }
        guard !thumbnailLoading.contains(file.id) else { return }
        thumbnailLoading.insert(file.id)
        thumbnailQueue.addOperation { [weak file] in
            guard let file = file else { return }
            let img = MetadataExtractor.loadThumbnail(for: file)
            DispatchQueue.main.async {
                file.thumbnail = img
                file.thumbnailLoaded = true
                self.thumbnailLoading.remove(file.id)
            }
        }
    }

    /// Optional: prioritize already-visible files by moving them to front
    func prioritizeThumbnails(for files: [ImageFile]) {
        for f in files { requestThumbnail(for: f) }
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
        // Clean up focused/anchor if no longer visible
        if let fid = focusedID, !filteredFiles.contains(where: { $0.id == fid }) {
            // Keep focusedID even if filtered out (inspector can still show), but clear anchor
        }
    }

    private func refreshAvailableYears() {
        let years = Set(allFiles.compactMap { $0.year })
        availableYears  = years.sorted(by: >)
        let months = Set(allFiles.compactMap { $0.month })
        availableMonths = months.sorted()
    }

    // MARK: - Selection (Select mode)

    func selectAll() {
        selectedIDs = Set(filteredFiles.map { $0.id })
        if !filteredFiles.isEmpty {
            // Anchor to first for shift behavior
            lastAnchorID = filteredFiles.first?.id
        }
    }

    func deselectAll() {
        selectedIDs = []
        lastAnchorID = focusedID
    }

    func toggleSelection(_ file: ImageFile) {
        if selectedIDs.contains(file.id) { selectedIDs.remove(file.id) }
        else                             { selectedIDs.insert(file.id) }
        lastAnchorID = file.id
    }

    func selectOnly(_ file: ImageFile) {
        selectedIDs = [file.id]
        focusedID = file.id
        lastAnchorID = file.id
    }

    /// Focus without mutating selection (Browse mode)
    func focus(_ file: ImageFile) {
        focusedID = file.id
        lastAnchorID = file.id
    }

    /// Range select between anchor and target (inclusive) in filteredFiles order
    func selectRange(to target: ImageFile) {
        guard let anchorID = lastAnchorID,
              let anchorIdx = filteredFiles.firstIndex(where: { $0.id == anchorID }),
              let targetIdx = filteredFiles.firstIndex(where: { $0.id == target.id })
        else {
            // No anchor: behave like selectOnly
            selectOnly(target)
            return
        }
        let lo = min(anchorIdx, targetIdx)
        let hi = max(anchorIdx, targetIdx)
        let rangeIDs = filteredFiles[lo...hi].map { $0.id }
        selectedIDs.formUnion(rangeIDs)
        focusedID = target.id
    }

    /// Central click handler — call from views with current modifier flags
    func handleClick(on file: ImageFile, shift: Bool, cmd: Bool) {
        // Shift takes precedence
        if isSelectMode {
            if shift {
                selectRange(to: file)
            } else if cmd {
                // Cmd toggles (same as plain click in selection mode)
                toggleSelection(file)
                focusedID = file.id
            } else {
                // Plain click in Selection Mode: toggle only the clicked photo, keep rest
                toggleSelection(file)
                focusedID = file.id
            }
        } else {
            // Browse mode: modifiers can still do selection without entering mode
            if shift {
                // If no selection yet, treat as range from focused/anchor
                if selectedIDs.isEmpty, focusedID != nil {
                    isSelectMode = true
                    selectRange(to: file)
                } else if !selectedIDs.isEmpty {
                    isSelectMode = true
                    selectRange(to: file)
                } else {
                    focus(file)
                }
            } else if cmd {
                // Cmd+click in Browse: start selection
                isSelectMode = true
                toggleSelection(file)
                focusedID = file.id
            } else {
                focus(file)
            }
        }
    }

    /// Keyboard navigation: move focus by offset in filteredFiles order
    func moveFocus(by offset: Int, extendSelection: Bool) {
        guard !filteredFiles.isEmpty else { return }
        let currentIdx: Int
        if let fid = focusedID, let idx = filteredFiles.firstIndex(where: { $0.id == fid }) {
            currentIdx = idx
        } else {
            currentIdx = 0
            focusedID = filteredFiles[0].id
            lastAnchorID = focusedID
            if isSelectMode && extendSelection { selectedIDs.insert(filteredFiles[0].id) }
            return
        }
        let newIdx = max(0, min(filteredFiles.count - 1, currentIdx + offset))
        let target = filteredFiles[newIdx]
        if isSelectMode && extendSelection {
            selectRange(to: target)
        } else if isSelectMode {
            // In select mode without shift: move focus and select only?
            // Keep selection but move focus
            focusedID = target.id
            lastAnchorID = target.id
        } else {
            focus(target)
        }
    }

    func handleSelectAllShortcut() {
        // Cmd+A: if not in select mode, enter it
        if !isSelectMode { isSelectMode = true }
        selectAll()
        if let first = filteredFiles.first { focusedID = first.id }
    }
}
