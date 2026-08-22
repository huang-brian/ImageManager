import SwiftUI
import AppKit

struct ImageViewerView: View {
    @EnvironmentObject var library: LibraryViewModel
    @ObservedObject var file: ImageFile
    @Environment(\.dismiss) var dismiss

    @State private var fullImage: NSImage?
    @State private var zoom: CGFloat = 1.0

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.filename).font(.headline).lineLimit(1)
                    Text(file.relativePath).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        if let idx = library.filteredFiles.firstIndex(where: { $0.id == file.id }), idx > 0 {
                            let prev = library.filteredFiles[idx - 1]
                            library.focus(prev)
                            load(file: prev)
                        }
                    } label: { Image(systemName: "chevron.left") }
                    .disabled(isFirst)
                    Button {
                        if let idx = library.filteredFiles.firstIndex(where: { $0.id == file.id }), idx < library.filteredFiles.count - 1 {
                            let next = library.filteredFiles[idx + 1]
                            library.focus(next)
                            load(file: next)
                        }
                    } label: { Image(systemName: "chevron.right") }
                    .disabled(isLast)
                    Divider().frame(height: 16)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
                    Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(12)
            Divider()
            // Image
            GeometryReader { geo in
                ScrollView([.horizontal, .vertical], showsIndicators: true) {
                    Group {
                        if let img = fullImage {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                                .scaleEffect(zoom)
                                .gesture(MagnificationGesture().onChanged { val in zoom = max(0.5, min(4.0, val)) })
                        } else if let thumb = file.thumbnail {
                            Image(nsImage: thumb)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                        } else {
                            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .background(Color(NSColor.windowBackgroundColor))
            }
            Divider()
            // Footer info
            HStack(spacing: 12) {
                Text(file.formattedDimensions).font(.caption).foregroundColor(.secondary)
                Text("·").foregroundColor(.secondary)
                Text(file.formattedFileSize).font(.caption).foregroundColor(.secondary)
                Text("·").foregroundColor(.secondary)
                Text(file.formattedDate).font(.caption).foregroundColor(.secondary)
                Spacer()
                Text("\(currentIndex + 1) of \(library.filteredFiles.count)").font(.caption).foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 800, minHeight: 600)
        .onAppear { load(file: file) }
        .onChange(of: file.id) { _, _ in load(file: file) }
    }

    private var currentIndex: Int {
        library.filteredFiles.firstIndex(where: { $0.id == file.id }) ?? 0
    }
    private var isFirst: Bool { currentIndex == 0 }
    private var isLast: Bool { currentIndex == library.filteredFiles.count - 1 }

    @State private var currentFile: ImageFile?

    private func load(file: ImageFile) {
        currentFile = file
        fullImage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let img = MetadataExtractor.loadFullImage(for: file)
            DispatchQueue.main.async { self.fullImage = img }
        }
    }
}
