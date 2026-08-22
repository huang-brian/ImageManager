import SwiftUI

struct FileListExportView: View {
    @EnvironmentObject var library: LibraryViewModel
    @Environment(\.dismiss) var dismiss

    @State private var config  = ExportListConfig()
    @State private var preview = ""
    @State private var copied  = false

    private var exportFiles: [ImageFile] {
        config.useCurrentFilter ? library.filteredFiles : library.allFiles
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            HSplitView {
                optionsPane
                    .frame(minWidth: 240, maxWidth: 280)
                previewPane
            }

            Divider()
            actionBar
        }
        .onAppear { rebuildPreview() }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Export File Names")
                    .font(.title2.bold())
                Text("\(exportFiles.count) file\(exportFiles.count == 1 ? "" : "s") will be listed")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Close") { dismiss() }
        }
        .padding()
    }

    // MARK: - Options pane

    private var optionsPane: some View {
        Form {
            Section("Scope") {
                Toggle(isOn: $config.useCurrentFilter) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Use current filter")
                        Text("\(library.filteredFiles.count) of \(library.allFiles.count) files")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .onChange(of: config.useCurrentFilter) { _, _ in rebuildPreview() }
            }

            Section("Path Style") {
                Picker("", selection: $config.pathStyle) {
                    ForEach(ExportListConfig.PathStyle.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .onChange(of: config.pathStyle) { _, _ in rebuildPreview() }
            }

            Section("Format") {
                Picker("", selection: $config.format) {
                    ForEach(ExportListConfig.Format.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .onChange(of: config.format) { _, _ in rebuildPreview() }

                if config.format == .csv {
                    Toggle("Include metadata columns", isOn: $config.includeMetadata)
                        .onChange(of: config.includeMetadata) { _, _ in rebuildPreview() }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Preview pane

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Preview")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.secondary)
                Spacer()
                Text(exportFiles.count > previewLimit
                     ? "Showing first \(previewLimit) of \(exportFiles.count) lines"
                     : "\(exportFiles.count) lines")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)

            ScrollView([.horizontal, .vertical]) {
                Text(preview.isEmpty ? "(no files)" : preview)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .textSelection(.enabled)
            }
            .background(Color(NSColor.textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(10)
        }
    }

    // MARK: - Action bar

    private var actionBar: some View {
        HStack(spacing: 12) {
            Spacer()

            Button {
                let text = ExportService.buildList(from: exportFiles, config: config)
                ExportService.copyToClipboard(text)
                withAnimation { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    withAnimation { copied = false }
                }
            } label: {
                Label(copied ? "Copied!" : "Copy to Clipboard",
                      systemImage: copied ? "checkmark" : "doc.on.clipboard")
                    .frame(minWidth: 160)
            }
            .tint(copied ? .green : .accentColor)
            .buttonStyle(.bordered)

            Button {
                let text = ExportService.buildList(from: exportFiles, config: config)
                ExportService.saveToFile(text, config: config)
            } label: {
                Label("Save File…", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    // MARK: - Preview builder

    private let previewLimit = 200

    private func rebuildPreview() {
        let full  = ExportService.buildList(from: exportFiles, config: config)
        let lines = full.components(separatedBy: "\n")
        if lines.count > previewLimit {
            let head = lines.prefix(previewLimit).joined(separator: "\n")
            preview  = head + "\n\n… and \(lines.count - previewLimit) more lines"
        } else {
            preview  = full
        }
    }
}
