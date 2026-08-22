import Foundation

enum SessionStore {
    private static let bookmarkKey = "lastRootBookmark"
    private static let pathKey = "lastRootPath"

    // MARK: - Bookmark

    static func saveBookmark(for url: URL) {
        do {
            let data = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(data, forKey: bookmarkKey)
            UserDefaults.standard.set(url.path, forKey: pathKey)
        } catch {
            print("[SessionStore] Failed to create bookmark: \(error)")
            UserDefaults.standard.set(url.path, forKey: pathKey)
        }
    }

    static func resolveBookmark() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else {
            // Fallback: try raw path (non-sandbox or pre-bookmark installs)
            if let path = UserDefaults.standard.string(forKey: pathKey) {
                let url = URL(fileURLWithPath: path)
                if FileManager.default.fileExists(atPath: url.path) { return url }
                // Stale path from another Mac (ad-hoc zip) — clear it
                print("[SessionStore] Stored path missing, clearing: \(path)")
                clear()
            }
            return nil
        }
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                // Bookmark is stale but still resolvable — re-save fresh one
                print("[SessionStore] Bookmark stale, refreshing")
                saveBookmark(for: url)
            }
            // Start accessing — caller should keep it active; we keep it active for app lifetime
            let didStart = url.startAccessingSecurityScopedResource()
            let exists = FileManager.default.fileExists(atPath: url.path)
            if !exists {
                print("[SessionStore] Bookmarked path no longer exists or not accessible on this Mac: \(url.path) — clearing")
                if didStart { url.stopAccessingSecurityScopedResource() }
                clear()
                return nil
            }
            return url
        } catch {
            print("[SessionStore] Failed to resolve bookmark (likely from another Mac): \(error) — clearing")
            clear()
            return nil
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        UserDefaults.standard.removeObject(forKey: pathKey)
    }

    static var lastStoredPath: String? {
        UserDefaults.standard.string(forKey: pathKey)
    }
}
