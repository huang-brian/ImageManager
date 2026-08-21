import Foundation

/// Copies image files to a destination, applying folder structure and rename rules.
struct FileCopier {

    // MARK: - Result

    struct CopyResult {
        var succeeded: Int = 0
        var skipped:   Int = 0
        var failed:    [(url: URL, error: Error)] = []

        var totalAttempted: Int { succeeded + skipped + failed.count }
    }

    // MARK: - Errors

    enum CopyError: LocalizedError {
        case noDestination
        var errorDescription: String? { "No destination folder was selected." }
    }

    // MARK: - Main copy entry point

    static func copy(
        files: [ImageFile],
        config: CopyConfig,
        onProgress: @escaping @Sendable (Int, Int, String) -> Void
    ) async throws -> CopyResult {

        guard let destination = config.destinationURL else { throw CopyError.noDestination }

        let fm = FileManager.default
        var result = CopyResult()

        // Sort by effective date ascending for sequential numbering to be chronological
        let sorted = files.sorted {
            ($0.effectiveDate ?? .distantPast) < ($1.effectiveDate ?? .distantPast)
        }

        for (index, file) in sorted.enumerated() {
            if Task.isCancelled { break }
            let seqNumber = index + config.sequentialStart
            onProgress(index + 1, sorted.count, file.filename)

            // 1. Determine target folder
            let targetFolder = resolveFolder(for: file,
                                             base: destination,
                                             structure: config.folderStructure)
            do {
                try fm.createDirectory(at: targetFolder,
                                       withIntermediateDirectories: true)
            } catch {
                result.failed.append((file.url, error))
                continue
            }

            // 2. Build new filename
            let newName = buildFilename(for: file,
                                        seqNumber: seqNumber,
                                        config: config)

            // 3. Resolve destination URL (handle conflicts)
            let rawDest = targetFolder.appendingPathComponent(newName)
            guard let destURL = resolveConflict(rawDest,
                                                resolution: config.conflictResolution,
                                                fm: fm)
            else {
                // nil means "skip"
                result.skipped += 1
                continue
            }

            // 4. Copy
            do {
                if config.conflictResolution == .overwrite,
                   fm.fileExists(atPath: destURL.path) {
                    try fm.removeItem(at: destURL)
                }
                try fm.copyItem(at: file.url, to: destURL)
                result.succeeded += 1
            } catch {
                result.failed.append((file.url, error))
            }
        }

        return result
    }

    // MARK: - Folder placement

    private static func resolveFolder(
        for file: ImageFile,
        base: URL,
        structure: FolderStructure
    ) -> URL {
        switch structure {

        case .flat:
            return base

        case .byYear:
            let year = file.year.map { String($0) } ?? "Unknown"
            return base.appendingPathComponent(year)

        case .byYearMonth:
            let year  = file.year.map  { String($0) } ?? "Unknown"
            let month = file.month.map { String(format: "%02d", $0) } ?? "00"
            return base.appendingPathComponent(year).appendingPathComponent(month)

        case .mirrorSource:
            // relativePath includes the filename; strip it to get just the folder
            let dir = (file.relativePath as NSString).deletingLastPathComponent
            return base.appendingPathComponent(dir)
        }
    }

    // MARK: - Filename building

    private static func buildFilename(
        for file: ImageFile,
        seqNumber: Int,
        config: CopyConfig
    ) -> String {
        let ext  = file.fileExtension.isEmpty ? "" : ".\(file.fileExtension)"
        let pad  = config.sequentialPadding
        let seq  = String(format: "%0\(pad)d", seqNumber)

        switch config.renameStrategy {

        case .keepOriginal:
            return file.filename

        case .sequential:
            return "\(seq)\(ext)"

        case .dateBased:
            if let date = file.effectiveDate {
                return config.dateFormat.format(date: date) + ext
            }
            return file.filename   // fallback: keep original if no date

        case .dateSequential:
            if let date = file.effectiveDate {
                return "\(config.dateFormat.format(date: date))_\(seq)\(ext)"
            }
            return "\(seq)\(ext)"
        }
    }

    // MARK: - Conflict resolution

    /// Returns the URL to write to, or nil if the file should be skipped.
    private static func resolveConflict(
        _ url: URL,
        resolution: ConflictResolution,
        fm: FileManager
    ) -> URL? {
        guard fm.fileExists(atPath: url.path) else { return url }   // no conflict

        switch resolution {
        case .skip:
            return nil

        case .overwrite:
            return url   // caller removes before copying

        case .autoRename:
            let base = url.deletingPathExtension().lastPathComponent
            let ext  = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
            let dir  = url.deletingLastPathComponent()
            var n = 1
            var candidate: URL
            repeat {
                candidate = dir.appendingPathComponent("\(base)_\(n)\(ext)")
                n += 1
            } while fm.fileExists(atPath: candidate.path)
            return candidate
        }
    }
}
