import SwiftUI

// MARK: - Date Conflict View

struct DateConflictView: View {
    @EnvironmentObject var library: LibraryViewModel
    @Environment(\.dismiss) var dismiss

    @State private var showOnlyUnresolved = false

    private var conflicts: [ImageFile] {
        let all = library.allFiles.filter { $0.hasConflict }
        return showOnlyUnresolved ? all : library.allFiles.filter {
            $0.hasConflict || $0.dateSource == .manual
        }.filter { $0.hasConflict }   // for now show only still-conflicted
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            bulkActions
            Divider()
            conflictList
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Resolve Date Conflicts")
                    .font(.title2.bold())
                Group {
                    if library.conflictCount == 0 {
                        Label("All conflicts resolved!", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                    } else {
                        Text("\(library.conflictCount) images have metadata and filename dates that differ by more than \(library.conflictThresholdDays) days.")
                            .foregroundColor(.secondary)
                    }
                }
                .font(.callout)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                HStack {
                    Text("Conflict threshold:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Stepper("\(library.conflictThresholdDays) days",
                            value: Binding(
                                get: { library.conflictThresholdDays },
                                set: { library.conflictThresholdDays = $0 }
                            ),
                            in: 0...365)
                    .font(.caption)
                    .frame(width: 130)
                }
            }
        }
        .padding()
    }

    // MARK: - Bulk action row

    private var bulkActions: some View {
        HStack(spacing: 12) {
            Text("Resolve all using:")
                .font(.callout)
                .foregroundColor(.secondary)

            Button("Metadata") {
                library.bulkResolveConflicts(using: .metadata)
            }
            .disabled(library.conflictCount == 0)

            Button("Directory") {
                library.bulkResolveConflicts(using: .directory)
            }
            .disabled(library.conflictCount == 0)

            Button("Filename") {
                library.bulkResolveConflicts(using: .filename)
            }
            .disabled(library.conflictCount == 0)

            Button("Filesystem") {
                library.bulkResolveConflicts(using: .fileSystem)
            }
            .disabled(library.conflictCount == 0)

            Spacer()

            Text("\(library.conflictCount) remaining")
                .font(.caption)
                .foregroundColor(library.conflictCount == 0 ? .green : .orange)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Conflict list

    private var conflictList: some View {
        Group {
            if library.allFiles.filter({ $0.hasConflict }).isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.green)
                    Text("No conflicts remaining")
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(library.allFiles.filter { $0.hasConflict }) { file in
                            ConflictRow(file: file)
                                .environmentObject(library)
                            Divider().padding(.leading, 80)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Individual conflict row

struct ConflictRow: View {
    @ObservedObject var file: ImageFile
    @EnvironmentObject var library: LibraryViewModel

    @State private var showManualPicker = false
    @State private var manualDate       = Date()

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        HStack(spacing: 12) {

            // Thumbnail
            ThumbnailView(file: file)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            // File info
            VStack(alignment: .leading, spacing: 2) {
                Text(file.filename)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(file.relativePath)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let dd = file.parsedDirectoryDate {
                    Label("Directory: \(dd.formatDescription)  ·  Confidence: \(dd.confidence.label)",
                          systemImage: "folder.fill")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else if let pd = file.parsedFilenameDate {
                    Label("Parsed as: \(pd.formatDescription)  ·  Confidence: \(pd.confidence.label)",
                          systemImage: "info.circle")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Text("Gap: \(file.conflictDaysDifference) days")
                    .font(.caption2)
                    .foregroundColor(.orange)
            }
            .frame(minWidth: 160, maxWidth: 220, alignment: .leading)

            Spacer()

            // Option buttons
            HStack(spacing: 8) {
                dateOptionButton("Metadata",   date: file.metadataDate,              source: .metadata,   file: file)
                dateOptionButton("Directory",  date: file.parsedDirectoryDate?.date, source: .directory,  file: file)
                dateOptionButton("Filename",   date: file.parsedFilenameDate?.date,  source: .filename,   file: file)
                dateOptionButton("Filesystem", date: file.fileBirthDate,             source: .fileSystem, file: file)

                // Manual
                Button {
                    manualDate = file.effectiveDate ?? Date()
                    showManualPicker = true
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "hand.point.right")
                            .font(.callout)
                        Text("Manual").font(.caption2)
                    }
                    .frame(width: 70)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(file.dateSource == .manual
                                  ? Color.accentColor.opacity(0.15)
                                  : Color(NSColor.controlBackgroundColor))
                    )
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showManualPicker, arrowEdge: .bottom) {
                    manualPickerPopover
                }
            }

            // Resolved indicator
            Image(systemName: file.hasConflict
                  ? "exclamationmark.triangle.fill"
                  : "checkmark.circle.fill")
                .foregroundColor(file.hasConflict ? .orange : .green)
                .frame(width: 20)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(file.hasConflict
                    ? Color.orange.opacity(0.04)
                    : Color.green.opacity(0.03))
    }

    // MARK: - Date option button

    @ViewBuilder
    private func dateOptionButton(
        _ label: String,
        date: Date?,
        source: DateSource,
        file: ImageFile
    ) -> some View {
        let isActive = file.dateSource == source && !file.hasConflict
        Button {
            guard date != nil else { return }
            library.resolveConflict(file, using: source)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if let d = date {
                    Text(Self.df.string(from: d))
                        .font(.caption)
                        .fontWeight(.medium)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("N/A")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 110, alignment: .leading)
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isActive
                          ? Color.accentColor.opacity(0.18)
                          : Color(NSColor.controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isActive ? Color.accentColor : Color.clear, lineWidth: 1.5)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(date == nil)
    }

    // MARK: - Manual date popover

    private var manualPickerPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a date manually")
                .font(.headline)
            DatePicker("", selection: $manualDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Spacer()
                Button("Cancel") { showManualPicker = false }
                Button("Apply") {
                    library.setManualDate(manualDate, for: file)
                    showManualPicker = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 300)
    }
}
