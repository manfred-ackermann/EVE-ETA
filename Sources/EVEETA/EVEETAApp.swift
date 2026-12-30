import SwiftUI

@main
struct EVEETAApp: App {
    @ViewState private var model = RouteViewModel(auth: AuthManager())
    @ViewState private var overlay = OverlayController()
    @AppStorage("compactMode") private var compact = false

    /// "EVE ETA 1.0.0", using the bundle version set by build-app.sh / release.sh.
    /// Falls back to "EVE ETA" when run outside an app bundle (e.g. `swift run`).
    static let windowTitle: String = {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty else { return "EVE ETA" }
        return "EVE ETA \(version)"
    }()

    var body: some Scene {
        Window(Self.windowTitle, id: "main") {
            ContentView()
                .environment(model)
                .environment(overlay)
                .task { overlay.attach(model) }
        }
        .windowResizability(.contentSize)   // lets the window snap to the compact layout
        .defaultSize(width: 1180, height: 720)
        .commands {
            CommandGroup(after: .toolbar) {
                Toggle("Compact Mode", isOn: $compact)
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                Divider()
                Toggle("Overlay (\(OverlayController.toggleShortcut) in game)", isOn: Binding(
                    get: { overlay.isVisible }, set: { overlay.isVisible = $0 }))
                    .keyboardShortcut("o", modifiers: [.command, .option])
                Toggle("Lock Overlay (\(OverlayController.lockShortcut) in game)", isOn: Binding(
                    get: { overlay.isLocked }, set: { overlay.isLocked = $0 }))
                    .disabled(!overlay.isVisible)
            }
            CommandGroup(after: .newItem) {
                Button("Clear Universe Cache") {
                    Task { await model.clearCache() }
                }
            }
        }
    }
}
