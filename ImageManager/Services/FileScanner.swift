import Foundation
import UniformTypeIdentifiers

/// Recursively scans a directory for image files, delivering batches via callbacks.
/// Marked as `actor` so callers can `await` it without data races.
actor FileScanner {

    // MARK: - Supported extensions

    static let supportedExtensions: Set<String> = [
        // Common
        "jpg", "jpeg", "png", "heic", "heif", "gif", "bmp", "webp",
        // TIFF
        "tiff", "tif",
        // RAW
        "raw", "cr2", "cr3", "nef", "nrw", "arw", "orf",
        "raf", "rw2", "dng", "pef", "srw", "x3f",
        // Other
        "psd", "svg"
    ]

    // MARK: - Progress

    struct ScanProgress {
        var filesScanned: Int = 0
        var imagesFound: Int  = 0
        var currentPath: String = ""
    }

    enum ScanError: Error {
        case cannotEnumerateDirectory(URL)
    }

    // MARK: - Scan

    func scan(
        rootURL: URL,
        batchSize: Int = 50,
        onProgress: @escaping @Sendable (ScanProgress) -> Void,
        onBatch:    @escaping @Sendable ([ImageFile])  -> Void
    ) async throws {

        let fm = FileManager.default
        let resourceKeys: [URLResourceKey] = [
            .isRegularFileKey,
            .fileSizeKey,
            .creationDateKey,
            .contentModificationDateKey
        ]

        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            throw ScanError.cannotEnumerateDirectory(rootURL)
        }

        var batch: [ImageFile] = []
        var progress = ScanProgress()

        for case let fileURL as URL in enumerator {
            if Task.isCancelled { break }

            // Only regular files
            guard let resourceValues = try? fileURL.resourceValues(forKeys: Set(resourceKeys)),
                  resourceValues.isRegularFile == true
            else { continue }

            progress.filesScanned += 1

            // Explicitly skip AppleDouble resource forks (._IMG_1234.JPG) and
            // other dotfiles even if enumerator's skipsHiddenFiles misses them
            // (e.g. when the hidden flag isn't set on a network volume).
            // These 12 `._*` files are why `find` counts 386 vs app's 374.
            let filename = fileURL.lastPathComponent
            if filename.hasPrefix("._") { continue }
            if filename.hasPrefix(".") { continue }

            // Filter by extension
            let ext = fileURL.pathExtension.lowercased()
            guard Self.supportedExtensions.contains(ext) else { continue }

            // Build relative path (strip root prefix + leading slash)
            var relative = fileURL.path
            if relative.hasPrefix(rootURL.path) {
                relative = String(relative.dropFirst(rootURL.path.count))
                if relative.hasPrefix("/") { relative = String(relative.dropFirst()) }
            }

            let file = ImageFile(url: fileURL, relativePath: relative)

            // Populate cheap file-system attributes
            if let size = resourceValues.fileSize {
                file.fileSize = Int64(size)
            }
            if let born = resourceValues.creationDate {
                file.fileBirthDate = born
            }

            progress.imagesFound += 1
            progress.currentPath = relative
            batch.append(file)

            if batch.count >= batchSize {
                let snapshot = batch
                batch = []
                onBatch(snapshot)
            }

            if progress.filesScanned % 25 == 0 {
                onProgress(progress)
            }
        }

        if !batch.isEmpty { onBatch(batch) }
        onProgress(progress)
    }
}
