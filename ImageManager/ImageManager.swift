import SwiftUI

@main
struct ImageManager: App {
    @StateObject private var library = LibraryViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .frame(minWidth: 960, minHeight: 640)
                .task { library.restoreSessionIfNeeded() }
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
                Button("Select All") { library.handleSelectAllShortcut() }
                    .keyboardShortcut("a", modifiers: .command)
                    .disabled(library.filteredFiles.isEmpty)

                Button("Deselect All") { library.deselectAll() }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                    .disabled(library.selectedIDs.isEmpty)

                Divider()

                Button(library.isSelectMode ? "Exit Selection Mode" : "Enter Selection Mode") {
                    library.isSelectMode.toggle()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(library.allFiles.isEmpty)
            }

            CommandGroup(after: .toolbar) {
                Button("Toggle Inspector") {
                    // Handled via AppStorage in ContentView; post notification
                    let current = UserDefaults.standard.bool(forKey: "showInspector")
                    // Default is true when missing, so flip accordingly
                    let hasKey = UserDefaults.standard.object(forKey: "showInspector") != nil
                    let effectiveCurrent = hasKey ? current : true
                    UserDefaults.standard.set(!effectiveCurrent, forKey: "showInspector")
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
            }

            CommandGroup(after: .sidebar) {
                Button("Export") {
                    NotificationCenter.default.post(name: NSNotification.Name("ShowExportSheet"), object: nil)
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(library.allFiles.isEmpty)
            }
        }
    }
}
