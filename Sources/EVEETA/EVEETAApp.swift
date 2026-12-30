import SwiftUI

@main
struct EVEETAApp: App {
    @ViewState private var model = RouteViewModel(auth: AuthManager())
    @AppStorage("compactMode") private var compact = false

    var body: some Scene {
        Window("EVE ETA", id: "main") {
            ContentView()
                .environment(model)
        }
        .windowResizability(.contentSize)   // lets the window snap to the compact layout
        .defaultSize(width: 1180, height: 720)
        .commands {
            CommandGroup(after: .toolbar) {
                Toggle("Compact Mode", isOn: $compact)
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            CommandGroup(after: .newItem) {
                Button("Clear Universe Cache") {
                    Task { await model.clearCache() }
                }
            }
        }
    }
}
