import Foundation
import AppKit
import UniformTypeIdentifiers

struct ExportService {

    // MARK: - Build list text

    static func buildList(from files: [ImageFile], config: ExportListConfig) -> String {
        var lines: [String] = []

        if config.format == .csv {
            // Header row
            var header = "Path"
            if config.includeMetadata {
                header += ",Date,Date Source,File Size,Dimensions"
            }
            lines.append(header)
        }

        for file in files {
            let pathPart: String
            switch config.pathStyle {
            case .filenameOnly: pathPart = file.filename
            case .relativePath: pathPart = file.relativePath
            case .fullPath:     pathPart = file.url.path
            }

            if config.format == .csv && config.includeMetadata {
                let date  = file.formattedDate
                let src   = file.dateSource.rawValue
                let size  = file.formattedFileSize
                let dims  = file.formattedDimensions

                // Quote fields that may contain commas
                let quoted = [pathPart, date, src, size, dims]
                    .map { field -> String in
                        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
                        return field.contains(",") ? "\"\(escaped)\"" : escaped
                    }
                lines.append(quoted.joined(separator: ","))
            } else {
                lines.append(pathPart)
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Clipboard

    static func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    // MARK: - Save to file (shows NSSavePanel)

    static func saveToFile(_ text: String, config: ExportListConfig) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true

        switch config.format {
        case .plainText:
            panel.allowedContentTypes     = [.plainText]
            panel.nameFieldStringValue    = "image-list.txt"
        case .csv:
            panel.allowedContentTypes     = [.commaSeparatedText]
            panel.nameFieldStringValue    = "image-list.csv"
        }

        panel.title  = "Save File List"
        panel.prompt = "Save"

        // Run on main thread
        DispatchQueue.main.async {
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                // Present a simple alert if write fails
                let alert = NSAlert(error: error)
                alert.runModal()
            }
        }
    }
}
