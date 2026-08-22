import SwiftUI

/// Renders a file's thumbnail once loaded, or a placeholder while loading.
struct ThumbnailView: View {
    @ObservedObject var file: ImageFile
    @EnvironmentObject var library: LibraryViewModel

    var body: some View {
        Group {
            if let image = file.thumbnail {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .aspectRatio(contentMode: .fill)
                    .allowsHitTesting(false)
            } else {
                placeholder
            }
        }
        .onAppear {
            if !file.thumbnailLoaded {
                library.requestThumbnail(for: file)
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            Color(NSColor.controlBackgroundColor)
            VStack(spacing: 4) {
                Image(systemName: iconForExtension(file.fileExtension))
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                if !file.thumbnailLoaded {
                    ProgressView().controlSize(.mini)
                }
            }
        }
    }

    private func iconForExtension(_ ext: String) -> String {
        switch ext {
        case "png", "jpg", "jpeg", "webp", "heic", "heif", "gif":
            return "photo"
        case "tiff", "tif":
            return "doc.richtext"
        case "cr2", "cr3", "nef", "arw", "dng", "raf", "orf", "rw2",
             "pef", "srw", "raw", "x3f", "nrw":
            return "camera.aperture"
        case "psd":
            return "rectangle.3.group"
        default:
            return "photo"
        }
    }
}
