import SwiftUI

struct ContentView: View {
    @EnvironmentObject var library: LibraryViewModel

    @State private var showConflicts     = false
    @State private var showCopyExport    = false
    @State private var showListExport    = false
    @State private var viewStyle: GalleryStyle = .grid

    enum GalleryStyle { case grid, list }

    var body: some View {
        Group {
            if library.rootURL == nil {
                WelcomeView()
            } else {
                mainLayout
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
        .toolbar { toolbarItems }
    }

    // MARK: - Main layout

    private var mainLayout: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            SidebarView()
                .environmentObject(library)
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            VStack(spacing: 0) {
                statusBar
                Divider()
                galleryBody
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

            if library.conflictCount > 0 {
                Button { showConflicts = true } label: {
                    Label("Resolve (\(library.conflictCount))",
                          systemImage: "exclamationmark.triangle")
                }
                .tint(.orange)
                .help("Open the date conflict resolver")
            }

            Button { showListExport = true } label: {
                Label("Export List", systemImage: "doc.plaintext")
            }
            .disabled(library.allFiles.isEmpty)
            .help("Export a list of all image filenames")

            Button { showCopyExport = true } label: {
                let n = library.selectedIDs.isEmpty
                    ? library.filteredFiles.count
                    : library.selectedIDs.count
                Label("Copy (\(n))", systemImage: "doc.on.doc")
            }
            .buttonStyle(.borderedProminent)
            .disabled(library.allFiles.isEmpty)
            .help(library.selectedIDs.isEmpty
                  ? "Copy all visible images to a new location"
                  : "Copy selected images to a new location")
        }
    }
}

// MARK: - Welcome screen

struct WelcomeView: View {
    @EnvironmentObject var library: LibraryViewModel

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

            Text("No originals are ever modified — all operations copy files to a new location.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
