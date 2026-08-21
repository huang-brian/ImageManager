import SwiftUI

@main
struct ImageManager: App {
    @StateObject private var library = LibraryViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            CommandGroup(after: .newItem) {
                Button("Open Folder…") {
                    library.selectFolder()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Rescan Folder") {
                    Task { await library.rescan() }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(library.rootURL == nil)
            }

            CommandGroup(after: .pasteboard) {
                Button("Select All") { library.selectAll() }
                    .keyboardShortcut("a", modifiers: .command)
                    .disabled(library.filteredFiles.isEmpty)

                Button("Deselect All") { library.deselectAll() }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                    .disabled(library.selectedIDs.isEmpty)
            }
        }
    }
}
