import SwiftUI

// MARK: - Grid view

struct GalleryGridView: View {
    @EnvironmentObject var library: LibraryViewModel
    @State private var searchText = ""

    private let columns = [GridItem(.adaptive(minimum: 148, maximum: 196), spacing: 8)]

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            content
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField("Search by filename or folder…", text: $searchText)
                .textFieldStyle(.plain)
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

// MARK: - List view

struct GalleryListView: View {
    @EnvironmentObject var library: LibraryViewModel

    var body: some View {
        Table(library.filteredFiles) {
            TableColumn("") { file in
                ThumbnailView(file: file)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .width(48)

            TableColumn("Filename & Path") { file in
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
            }

            TableColumn("Date") { file in
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.formattedDate)
                        .lineLimit(1)
                    Label(file.dateSource.rawValue, systemImage: file.dateSource.systemImage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .width(min: 130, ideal: 160, max: 200)

            TableColumn("Dimensions") { file in
                Text(file.formattedDimensions)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .width(min: 80, ideal: 100, max: 120)

            TableColumn("Size") { file in
                Text(file.formattedFileSize)
                    .foregroundColor(.secondary)
            }
            .width(min: 60, ideal: 80, max: 100)

            TableColumn("Conflict") { file in
                if file.hasConflict {
                    Label("\(file.conflictDaysDifference)d gap",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                        .font(.caption)
                }
            }
            .width(90)
        }
    }
}

// MARK: - Thumbnail cell (grid item)

struct ThumbnailCell: View {
    @ObservedObject var file: ImageFile
    @EnvironmentObject var library: LibraryViewModel

    var isSelected: Bool { library.selectedIDs.contains(file.id) }

    var body: some View {
        VStack(spacing: 5) {
            ZStack(alignment: .topLeading) {
                ThumbnailView(file: file)
                    .frame(width: 148, height: 118)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 3)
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

                // Selection tick (top-right)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white, Color.accentColor)
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .trailing)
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
        .onTapGesture { library.toggleSelection(file) }
    }
}
