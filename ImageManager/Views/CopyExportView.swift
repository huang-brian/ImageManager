import SwiftUI

struct CopyExportView: View {
    @EnvironmentObject var library: LibraryViewModel
    @Environment(\.dismiss) var dismiss

    @State private var config      = CopyConfig()
    @State private var isCopying   = false
    @State private var copyDone    = false
    @State private var copyResult: FileCopier.CopyResult?
    @State private var progress: (current: Int, total: Int, name: String) = (0, 1, "")

    // Files to act on: selected if any, else all filtered
    private var targetFiles: [ImageFile] {
        library.selectedIDs.isEmpty ? library.filteredFiles : library.selectedFiles
    }

    var body: some View {
        VStack(spacing: 0) {
            // Title bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Export Photos")
                        .font(.title2.bold())
                    Text("\(targetFiles.count) file\(targetFiles.count == 1 ? "" : "s")" +
                         (library.selectedIDs.isEmpty ? " (all visible)" : " (selected)"))
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }
            }
            .padding()

            Divider()

            // Main form
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {

                    // ── Destination ─────────────────────────────────────────
                    formSection("1  Destination Folder") {
                        HStack {
                            Image(systemName: "folder.fill")
                                .foregroundColor(config.destinationURL == nil ? .secondary : .accentColor)
                            if let dest = config.destinationURL {
                                Text(dest.path)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            } else {
                                Text("No folder chosen")
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("Choose…") { pickDestination() }
                                .buttonStyle(.bordered)
                        }
                        .padding(10)
                        .background(Color(NSColor.controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    // ── Folder structure ────────────────────────────────────
                    formSection("2  Folder Structure") {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(FolderStructure.allCases) { s in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: config.folderStructure == s
                                          ? "largecircle.fill.circle" : "circle")
                                        .foregroundColor(config.folderStructure == s
                                                         ? .accentColor : .secondary)
                                        .padding(.top, 1)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(s.rawValue).fontWeight(.medium)
                                        Text(s.description)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { config.folderStructure = s }
                            }
                        }
                    }

                    // ── Rename ──────────────────────────────────────────────
                    formSection("3  Rename Files") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(RenameStrategy.allCases) { r in
                                HStack(spacing: 8) {
                                    Image(systemName: config.renameStrategy == r
                                          ? "largecircle.fill.circle" : "circle")
                                        .foregroundColor(config.renameStrategy == r
                                                         ? .accentColor : .secondary)
                                    Text(r.rawValue)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { config.renameStrategy = r }
                            }

                            // Sequential options
                            if config.renameStrategy == .sequential ||
                               config.renameStrategy == .dateSequential {
                                HStack(spacing: 16) {
                                    HStack {
                                        Text("Start at:")
                                            .font(.callout)
                                            .foregroundColor(.secondary)
                                        TextField("", value: $config.sequentialStart,
                                                  format: .number)
                                            .frame(width: 52)
                                            .textFieldStyle(.roundedBorder)
                                    }
                                    HStack {
                                        Text("Digits:")
                                            .font(.callout)
                                            .foregroundColor(.secondary)
                                        Picker("", selection: $config.sequentialPadding) {
                                            ForEach([3, 4, 5, 6], id: \.self) { p in
                                                Text("\(p)").tag(p)
                                            }
                                        }
                                        .frame(width: 60)
                                    }
                                }
                                .padding(.leading, 24)
                            }

                            // Date format options
                            if config.renameStrategy == .dateBased ||
                               config.renameStrategy == .dateSequential {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Date format:")
                                        .font(.callout)
                                        .foregroundColor(.secondary)
                                        .padding(.leading, 24)
                                    Picker("", selection: $config.dateFormat) {
                                        ForEach(DateRenameFormat.allCases) { f in
                                            Text(f.rawValue).tag(f)
                                        }
                                    }
                                    .pickerStyle(.radioGroup)
                                    .padding(.leading, 32)

                                    // Live preview
                                    if let sample = targetFiles.first(where: { $0.effectiveDate != nil }),
                                       let date   = sample.effectiveDate {
                                        let preview = buildPreviewName(date: date,
                                                                       ext: sample.fileExtension)
                                        HStack(spacing: 4) {
                                            Image(systemName: "eye")
                                                .font(.caption)
                                            Text("e.g.  \(preview)")
                                                .font(.caption)
                                                .fontDesign(.monospaced)
                                        }
                                        .foregroundColor(.accentColor)
                                        .padding(.leading, 32)
                                    }
                                }
                            }
                        }
                    }

                    // ── Conflict resolution ─────────────────────────────────
                    formSection("4  If file already exists in destination folder") {
                        Picker("", selection: $config.conflictResolution) {
                            ForEach(ConflictResolution.allCases) { c in
                                Text(c.rawValue).tag(c)
                            }
                        }
                        .pickerStyle(.radioGroup)
                    }
                }
                .padding(.bottom, 12)
            }

            Divider()

            // Footer: progress / result / copy button
            footer
        }
    }

    // MARK: - Footer

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 10) {
            if isCopying {
                ProgressView(value: Double(progress.current),
                             total: Double(max(progress.total, 1)))
                HStack {
                    Text("Exporting \(progress.current) of \(progress.total):")
                    Text(progress.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundColor(.secondary)
                }
                .font(.caption)
            } else if copyDone, let result = copyResult {
                HStack(spacing: 16) {
                    Label("\(result.succeeded) copied",
                          systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    if result.skipped > 0 {
                        Label("\(result.skipped) skipped",
                              systemImage: "forward.fill")
                            .foregroundColor(.secondary)
                    }
                    if !result.failed.isEmpty {
                        Label("\(result.failed.count) failed",
                              systemImage: "xmark.circle.fill")
                            .foregroundColor(.red)
                    }
                }
                .font(.callout)
            }

            HStack {
                Spacer()
                if copyDone {
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { Task { await runCopy() } } label: {
                        Label("Export \(targetFiles.count) File\(targetFiles.count == 1 ? "" : "s")",
                              systemImage: "square.and.arrow.up.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!config.isValid || isCopying)
                }
            }
        }
        .padding()
    }

    // MARK: - Actions

    private func pickDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles       = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choose Destination"
        if panel.runModal() == .OK { config.destinationURL = panel.url }
    }

    private func runCopy() async {
        isCopying = true
        copyDone  = false
        let files = targetFiles
        let cfg   = config
        do {
            let result = try await FileCopier.copy(
                files: files,
                config: cfg,
                onProgress: { cur, tot, name in
                    Task { @MainActor in
                        self.progress = (cur, tot, name)
                    }
                }
            )
            copyResult = result
        } catch {
            copyResult = FileCopier.CopyResult()
        }
        isCopying = false
        copyDone  = true
    }

    // MARK: - Helpers

    private func buildPreviewName(date: Date, ext: String) -> String {
        let e   = ext.isEmpty ? "" : ".\(ext)"
        let pad = config.sequentialPadding
        switch config.renameStrategy {
        case .sequential:        return String(format: "%0\(pad)d\(e)", config.sequentialStart)
        case .dateBased:         return config.dateFormat.format(date: date) + e
        case .dateSequential:
            let d = config.dateFormat.format(date: date)
            let n = String(format: "%0\(pad)d", config.sequentialStart)
            return "\(d)_\(n)\(e)"
        default:                 return "original-name\(e)"
        }
    }

    @ViewBuilder
    private func formSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            content()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        Divider().padding(.horizontal, 20)
    }
}
