import SwiftUI
import AppKit

// MARK: - Grid view

struct GalleryGridView: View {
    @EnvironmentObject var library: LibraryViewModel
    @State private var searchText = ""
    @FocusState private var searchFieldFocused: Bool

    private let columns = [GridItem(.adaptive(minimum: 148, maximum: 196), spacing: 8)]

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            content
        }
        .onChange(of: library.focusSearch) { _, focused in
            if focused {
                searchFieldFocused = true
                library.focusSearch = false
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField("Search by filename or folder…", text: $searchText)
                .textFieldStyle(.plain)
                .focused($searchFieldFocused)
                .onChange(of: searchText) { _, val in
                    library.filter.searchText = val
                    library.applyFiltersAndSort()
                }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    library.filter.searchText = ""
                    library.applyFiltersAndSort()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(NSColor.controlBackgroundColor))
    }

    @ViewBuilder
    private var content: some View {
        if library.filteredFiles.isEmpty && !library.isScanning {
            emptyState
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(library.filteredFiles) { file in
                        ThumbnailCell(file: file)
                            .environmentObject(library)
                    }
                }
                .padding(12)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: library.filter.isActive ? "line.3.horizontal.decrease.circle"
                                                      : "photo.stack")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text(library.filter.isActive
                 ? "No images match the current filter"
                 : "No images found in this folder")
                .foregroundColor(.secondary)
            if library.filter.isActive {
                Button("Clear Filters") {
                    library.filter = GalleryFilter()
                    library.applyFiltersAndSort()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - List view (custom List to support Select/Browse semantics)

struct GalleryListView: View {
    @EnvironmentObject var library: LibraryViewModel

    var body: some View {
        if library.filteredFiles.isEmpty && !library.isScanning {
            VStack(spacing: 12) {
                Image(systemName: "photo.stack").font(.system(size: 36)).foregroundStyle(.tertiary)
                Text("No images").foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    // Header
                    HStack(spacing: 8) {
                        if library.isSelectMode { Text("").frame(width: 20) }
                        Text("Preview").frame(width: 48, alignment: .leading)
                        Text("Filename & Path").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Date").frame(width: 160, alignment: .leading)
                        Text("Dimensions").frame(width: 100, alignment: .leading)
                        Text("Size").frame(width: 80, alignment: .trailing)
                        Text("").frame(width: 70)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(NSColor.controlBackgroundColor))

                    Divider()

                    ForEach(library.filteredFiles) { file in
                        ListRow(file: file)
                            .environmentObject(library)
                        Divider().opacity(0.5)
                    }
                }
            }
        }
    }
}

private struct ListRow: View {
    @ObservedObject var file: ImageFile
    @EnvironmentObject var library: LibraryViewModel

    var isSelected: Bool { library.selectedIDs.contains(file.id) }
    var isFocused: Bool { library.focusedID == file.id }

    var body: some View {
        HStack(spacing: 8) {
            if library.isSelectMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .accentColor : .secondary.opacity(0.6))
                    .font(.system(size: 16))
                    .frame(width: 20)
            }

            ThumbnailView(file: file)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(isFocused ? Color.accentColor.opacity(0.8) : Color.clear, lineWidth: isFocused ? 2 : 0)
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(file.filename)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(file.relativePath)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(file.formattedDate).lineLimit(1)
                Label(file.dateSource.rawValue, systemImage: file.dateSource.systemImage)
                    .font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            .frame(width: 160, alignment: .leading)

            Text(file.formattedDimensions)
                .foregroundColor(.secondary).lineLimit(1)
                .frame(width: 100, alignment: .leading)

            Text(file.formattedFileSize)
                .foregroundColor(.secondary)
                .frame(width: 80, alignment: .trailing)

            Group {
                if file.hasConflict {
                    Label("\(file.conflictDaysDifference)d gap", systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange).font(.caption)
                } else { Text("") }
            }
            .frame(width: 70, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            isSelected ? Color.accentColor.opacity(0.15) :
            isFocused ? Color.accentColor.opacity(0.08) : Color.clear
        )
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded {
            library.focus(file)
            library.viewerFile = file
        })
        .simultaneousGesture(TapGesture(count: 1).onEnded {
            let flags = NSEvent.modifierFlags
            let shift = flags.contains(.shift)
            let cmd = flags.contains(.command)
            library.handleClick(on: file, shift: shift, cmd: cmd)
        })
    }
}

// MARK: - Thumbnail cell (grid item)

struct ThumbnailCell: View {
    @ObservedObject var file: ImageFile
    @EnvironmentObject var library: LibraryViewModel

    var isSelected: Bool { library.selectedIDs.contains(file.id) }
    var isFocused: Bool { library.focusedID == file.id }

    var body: some View {
        VStack(spacing: 5) {
            ZStack(alignment: .topLeading) {
                ThumbnailView(file: file)
                    .frame(width: 148, height: 118)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(borderColor, lineWidth: borderWidth)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 2, x: 0, y: 1)

                // Conflict badge (top-left)
                if file.hasConflict {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .padding(4)
                        .background(Color(NSColor.windowBackgroundColor).opacity(0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .padding(4)
                }

                // Selection tick (top-right) — shown in Select mode or when selected
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white, Color.accentColor)
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else if library.isSelectMode {
                    Image(systemName: "circle")
                        .foregroundColor(.white.opacity(0.9))
                        .shadow(radius: 1)
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                // Focus ring indicator dot bottom-right when focused but not selected
                if isFocused && !isSelected && !library.isSelectMode {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 8, height: 8)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
            .frame(width: 148, height: 118)

            Text(file.filename)
                .font(.caption)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 148)

            Text(file.formattedDate)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded {
            library.focus(file)
            library.viewerFile = file
        })
        .simultaneousGesture(TapGesture(count: 1).onEnded {
            let flags = NSEvent.modifierFlags
            let shift = flags.contains(.shift)
            let cmd = flags.contains(.command)
            library.handleClick(on: file, shift: shift, cmd: cmd)
        })
    }

    private var borderColor: Color {
        if isSelected { return Color.accentColor }
        if isFocused { return Color.accentColor.opacity(0.7) }
        return Color.clear
    }

    private var borderWidth: CGFloat {
        if isSelected { return 3 }
        if isFocused { return 2 }
        return 0
    }
}
