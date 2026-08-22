import SwiftUI
import AppKit

// MARK: - Space Key Preview Modifier

private struct SpaceKeyPreviewModifier: ViewModifier {
    @Binding var viewerFile: ImageFile?
    @EnvironmentObject var library: LibraryViewModel

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didUpdateNotification)) { _ in
                // Monitor space key via event loop
            }
            .background(
                KeyEventCapture(
                    onSpacePress: {
                        if let focused = library.focusedFile ?? library.selectedFiles.first {
                            viewerFile = focused
                        }
                    },
                    onSpaceRelease: {
                        viewerFile = nil
                    }
                )
            )
    }
}

private struct KeyEventCapture: NSViewRepresentable {
    var onSpacePress: () -> Void
    var onSpaceRelease: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = KeyEventView()
        view.onSpacePress = onSpacePress
        view.onSpaceRelease = onSpaceRelease
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private class KeyEventView: NSView {
    var onSpacePress: (() -> Void)?
    var onSpaceRelease: (() -> Void)?

    override func awakeFromNib() {
        super.awakeFromNib()
        setupMonitoring()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupMonitoring()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupMonitoring()
    }

    private func setupMonitoring() {
        DispatchQueue.main.async {
            NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
                if event.keyCode == 49 { // Space key code
                    if event.type == .keyDown {
                        self?.onSpacePress?()
                    } else if event.type == .keyUp {
                        self?.onSpaceRelease?()
                    }
                }
                return event
            }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var library: LibraryViewModel

    @State private var showConflicts     = false
    @State private var showCopyExport    = false
    @State private var showListExport    = false
    @State private var viewStyle: GalleryStyle = .grid
    @AppStorage("showInspector") private var showInspector = true

    enum GalleryStyle { case grid, list }

    var body: some View {
        Group {
            if library.rootURL == nil {
                WelcomeView(lastPath: SessionStore.lastStoredPath)
            } else {
                mainLayout
            }
        }
        .onAppear {
            library.restoreSessionIfNeeded()
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("ShowExportSheet"),
                object: nil,
                queue: .main
            ) { _ in
                showCopyExport = true
            }
        }
        .sheet(isPresented: $showConflicts) {
            DateConflictView()
                .environmentObject(library)
                .frame(minWidth: 860, minHeight: 560)
        }
        .sheet(isPresented: $showCopyExport) {
            CopyExportView()
                .environmentObject(library)
                .frame(minWidth: 600, minHeight: 520)
        }
        .sheet(isPresented: $showListExport) {
            FileListExportView()
                .environmentObject(library)
                .frame(minWidth: 680, minHeight: 460)
        }
        .sheet(item: $library.viewerFile) { file in
            ImageViewerView(file: file)
                .environmentObject(library)
                .frame(minWidth: 800, minHeight: 600)
        }
        .toolbar { toolbarItems }
        .focusable()
        .onMoveCommand { direction in
            switch direction {
            case .up: library.moveFocus(by: -1, extendSelection: NSEvent.modifierFlags.contains(.shift))
            case .down: library.moveFocus(by: 1, extendSelection: NSEvent.modifierFlags.contains(.shift))
            case .left: library.moveFocus(by: -1, extendSelection: NSEvent.modifierFlags.contains(.shift))
            case .right: library.moveFocus(by: 1, extendSelection: NSEvent.modifierFlags.contains(.shift))
            @unknown default: break
            }
        }
        .onExitCommand { if library.isSelectMode { library.isSelectMode = false } }
        .onKeyPress(.init("a"), phases: .down) { press in
            if NSEvent.modifierFlags.contains(.command) {
                library.handleSelectAllShortcut()
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.return, phases: .down) { press in
            if let focused = library.focusedFile ?? library.selectedFiles.first {
                library.viewerFile = focused
            }
            return .handled
        }
        .onKeyPress(.init("f"), phases: .down) { press in
            if NSEvent.modifierFlags.contains(.command) {
                library.focusSearch = true
                return .handled
            }
            return .ignored
        }
        .modifier(SpaceKeyPreviewModifier(viewerFile: $library.viewerFile))
    }

    // MARK: - Main layout

    private var mainLayout: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            SidebarView()
                .environmentObject(library)
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            Group {
                if showInspector {
                    HSplitView {
                        VStack(spacing: 0) {
                            statusBar
                            Divider()
                            galleryBody
                        }
                        .frame(minWidth: 380)
                        .layoutPriority(1)
                        InspectorView()
                            .environmentObject(library)
                            .frame(minWidth: 280, idealWidth: 300, maxWidth: 380)
                    }
                } else {
                    VStack(spacing: 0) {
                        statusBar
                        Divider()
                        galleryBody
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var galleryBody: some View {
        switch viewStyle {
        case .grid: GalleryGridView().environmentObject(library)
        case .list: GalleryListView().environmentObject(library)
        }
    }

    // MARK: - Status bar

    private var statusBar: some View {
        HStack(spacing: 8) {
            Text("\(library.filteredFiles.count) of \(library.allFiles.count) images")
                .foregroundColor(.secondary)

            if !library.selectedIDs.isEmpty {
                Text("·")
                Text("\(library.selectedIDs.count) selected")
                    .foregroundColor(.accentColor)
            }
            if library.isSelectMode {
                Text("· Selection Mode").foregroundColor(.accentColor).fontWeight(.medium)
            }

            Spacer()

            if library.conflictCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("\(library.conflictCount) date conflicts")
                }
                .foregroundColor(.orange)
                .onTapGesture { showConflicts = true }
            }

            if library.isScanning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(library.scanProgress.currentPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 320)
                }
                .foregroundColor(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {

        // Left – folder & scan
        ToolbarItemGroup(placement: .navigation) {
            Button { library.selectFolder() } label: {
                Label("Open Folder", systemImage: "folder.badge.plus")
            }
            .help("Choose a root folder to scan")

            if library.rootURL != nil {
                Button { Task { await library.rescan() } } label: {
                    Label("Rescan", systemImage: "arrow.clockwise")
                }
                .help("Rescan the current folder")
                .disabled(library.isScanning)
            }
        }

        // Right – view toggle + actions
        ToolbarItemGroup(placement: .primaryAction) {

            Picker("View Style", selection: $viewStyle) {
                Image(systemName: "square.grid.3x3").tag(GalleryStyle.grid)
                Image(systemName: "list.bullet"     ).tag(GalleryStyle.list)
            }
            .pickerStyle(.segmented)
            .frame(width: 72)
            .help("Switch between grid and list view")

            Divider()

            // Selection mode toggle (Photos.app convention)
            Group {
                if library.isSelectMode {
                    Button { library.isSelectMode.toggle() } label: {
                        Label("Done", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button { library.isSelectMode.toggle() } label: {
                        Label("Select", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .help(library.isSelectMode ? "Exit selection mode (Esc)" : "Enter selection mode to select photos")
            .disabled(library.allFiles.isEmpty)

            Button {
                showInspector.toggle()
            } label: {
                Label("Inspector", systemImage: showInspector ? "sidebar.trailing" : "sidebar.trailing")
            }
            .help(showInspector ? "Hide Inspector" : "Show Inspector")
            .disabled(library.allFiles.isEmpty)

            Divider()

            if library.conflictCount > 0 {
                Button { showConflicts = true } label: {
                    Label("Resolve (\(library.conflictCount))",
                          systemImage: "exclamationmark.triangle")
                }
                .tint(.orange)
                .help("Open the date conflict resolver")
            }

            Button { showListExport = true } label: {
                Label("Export File Names", systemImage: "doc.on.doc")
            }
            .disabled(library.allFiles.isEmpty)
            .help("Export a list of all image filenames")

            Button { showCopyExport = true } label: {
                let n = library.selectedIDs.isEmpty
                    ? library.filteredFiles.count
                    : library.selectedIDs.count
                Label("Export (\(n))", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
            .disabled(library.allFiles.isEmpty)
            .help(library.selectedIDs.isEmpty
                  ? "Export all visible images to a new location"
                  : "Export selected images to a new location")
        }
    }
}

// MARK: - Welcome screen

struct WelcomeView: View {
    @EnvironmentObject var library: LibraryViewModel
    var lastPath: String? = nil

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 80))
                .foregroundStyle(.tertiary)

            Text("Image Archive Manager")
                .font(.largeTitle.bold())

            Text("Choose a folder containing your images.\nAll subfolders will be scanned automatically.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)

            Button("Choose Folder…") { library.selectFolder() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)

            if let lastPath, !lastPath.isEmpty {
                Text("Previous folder not found:\n\(lastPath)")
                    .font(.caption)
                    .foregroundColor(.orange)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .padding(.horizontal, 24)
            }

            Text("No originals are ever modified — all operations copy files to a new location.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
