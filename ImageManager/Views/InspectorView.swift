import SwiftUI
import AppKit

struct InspectorView: View {
    @EnvironmentObject var library: LibraryViewModel

    var body: some View {
        Group {
            if library.isSelectMode && !library.selectedIDs.isEmpty && library.selectedIDs.count > 1 {
                multiSelectionView
            } else if let file = library.focusedFile ?? library.selectedFiles.first {
                singleFileView(file: file)
            } else if let file = library.filteredFiles.first, library.allFiles.count == 1 {
                singleFileView(file: file)
            } else {
                emptyView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
    }

    // MARK: - Multi

    private var multiSelectionView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("\(library.selectedIDs.count) photos selected", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundColor(.accentColor)
                    .padding(.top, 12)

                if let first = library.selectedFiles.first {
                    Text("Focused: \(first.filename)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Divider()

                Button("Deselect All") { library.deselectAll() }
                    .buttonStyle(.bordered)
                Button("Exit Selection Mode") { library.isSelectMode = false }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Single

    private func singleFileView(file: ImageFile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Preview
                previewSection(file: file)

                Divider()

                // File info
                sectionHeader("File")
                infoRow(label: "Filename", value: file.filename, mono: true)
                infoRow(label: "Extension", value: file.fileExtension.uppercased())
                infoRow(label: "Size", value: file.formattedFileSize)
                if let dims = file.dimensions {
                    infoRow(label: "Dimensions", value: "\(Int(dims.width)) × \(Int(dims.height))")
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Folder")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.secondary)
                        .textCase(.uppercase)
                    Text(enclosingFolderDisplay(for: file))
                        .font(.caption.monospaced())
                        .lineLimit(.max)
                        .truncationMode(.tail)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([file.url])
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .buttonStyle(.link)
                .font(.caption)

                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(file.url.path, forType: .string)
                } label: {
                    Label("Copy Path", systemImage: "doc.on.doc")
                }
                .buttonStyle(.link)
                .font(.caption)

                Divider()

                // Dates
                sectionHeader("Dates")
                dateRow(label: "Effective", date: file.effectiveDate, source: file.dateSource)
                if let d = file.metadataDate {
                    dateRow(label: "EXIF", date: d, source: .metadata)
                } else {
                    infoRow(label: "EXIF", value: "—")
                }
                if let dd = file.parsedDirectoryDate {
                    VStack(alignment: .leading, spacing: 2) {
                        dateRow(label: "Directory", date: dd.date, source: .directory)
                        Text("\(dd.formatDescription) · \(dd.confidence.label)\(dd.isPartial ? " · Partial" : "")")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                } else if let pd = file.parsedFilenameDate {
                    VStack(alignment: .leading, spacing: 2) {
                        dateRow(label: "Filename", date: pd.date, source: .filename)
                        Text("\(pd.formatDescription) · \(pd.confidence.label)\(pd.isPartial ? " · Partial" : "")")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                } else {
                    infoRow(label: "Parsed", value: "— (no date found in name or path)")
                }
                if let d = file.fileBirthDate {
                    dateRow(label: "Created", date: d, source: .fileSystem)
                }
                if file.dateSource == .manual, let d = file.resolvedDate {
                    dateRow(label: "Manual", date: d, source: .manual)
                }

                if file.hasConflict {
                    Label("Conflict: \(file.conflictDaysDifference)d gap between EXIF and filename", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .lineLimit(.max)
                }

                Divider()

                // Path
                sectionHeader("Location")
                Text(file.relativePath)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(.max)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let root = library.rootURL {
                    Text(root.path)
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.7))
                        .lineLimit(.max)
                        .truncationMode(.tail)
                        .textSelection(.enabled)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
    }

    private func previewSection(file: ImageFile) -> some View {
        VStack(spacing: 8) {
            ThumbnailView(file: file)
                .frame(height: 180)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.2), lineWidth: 1))

            Text(file.filename)
                .font(.callout.weight(.medium))
                .lineLimit(.max)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)

            Text(file.formattedDate)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(.max)
            Label(file.dateSource.rawValue, systemImage: file.dateSource.systemImage)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(.max)
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 36))
                .foregroundStyle(.tertiary)
            Text("No Selection")
                .font(.headline)
                .foregroundColor(.secondary)
            Text(library.isSelectMode ? "Click photos to select them." : "Click a photo to inspect it.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundColor(.secondary)
            .textCase(.uppercase)
    }

    private func infoRow(label: String, value: String, mono: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            Text(value)
                .font(mono ? .caption.monospaced() : .caption)
                .lineLimit(.max)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dateRow(label: String, date: Date?, source: DateSource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
            if let d = date {
                VStack(alignment: .leading, spacing: 1) {
                    Text(formatted(d))
                        .font(.caption)
                        .lineLimit(.max)
                    Label(source.rawValue, systemImage: source.systemImage)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(.max)
                }
            } else {
                Text("—")
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formatted(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    private func enclosingFolderDisplay(for file: ImageFile) -> String {
        let dir = (file.relativePath as NSString).deletingLastPathComponent
        if dir.isEmpty || dir == "." { return "(root)" }
        return dir
    }
}
