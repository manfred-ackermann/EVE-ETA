import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI

/// Owns the floating HUD panel that sits on top of the game (including full-screen EVE).
/// It never touches the game client: it's an ordinary always-on-top, see-through window.
@MainActor
@Observable
final class OverlayController {
    var isVisible = false {
        didSet {
            guard isVisible != oldValue else { return }
            UserDefaults.standard.set(isVisible, forKey: "overlayVisible")
            updatePanel()
        }
    }
    /// Locked = click-through: mouse events go to whatever is underneath (the game).
    var isLocked: Bool = UserDefaults.standard.bool(forKey: "overlayLocked") {
        didSet {
            UserDefaults.standard.set(isLocked, forKey: "overlayLocked")
            panel?.ignoresMouseEvents = isLocked
        }
    }
    /// Background opacity of the HUD.
    var opacity: Double = (UserDefaults.standard.object(forKey: "overlayOpacity") as? Double) ?? 0.6 {
        didSet { UserDefaults.standard.set(opacity, forKey: "overlayOpacity") }
    }

    /// Width in points, so it can line up with the game's Route panel.
    var width: Double = (UserDefaults.standard.object(forKey: "overlayWidth") as? Double) ?? 300 {
        didSet { UserDefaults.standard.set(width, forKey: "overlayWidth") }
    }
    static let widthChoices: [Double] = [240, 270, 300, 330, 360, 400]

    static let toggleShortcut = "⌃⌥E"
    static let lockShortcut = "⌃⌥L"

    @ObservationIgnored private var panel: OverlayPanel?
    @ObservationIgnored private weak var model: RouteViewModel?
    @ObservationIgnored private var attached = false

    /// Connects the overlay to the app's data, registers the global hotkeys and restores
    /// the overlay if it was open last time.
    func attach(_ model: RouteViewModel) {
        guard !attached else { return }
        attached = true
        self.model = model

        GlobalHotKeys.shared.register(keyCode: kVK_ANSI_E, modifiers: controlKey | optionKey) { [weak self] in
            self?.isVisible.toggle()
        }
        GlobalHotKeys.shared.register(keyCode: kVK_ANSI_L, modifiers: controlKey | optionKey) { [weak self] in
            guard let self else { return }
            if !self.isVisible { self.isVisible = true }
            self.isLocked.toggle()
        }

        if UserDefaults.standard.bool(forKey: "overlayVisible") {
            isVisible = true
            updatePanel()
        }
    }

    private func updatePanel() {
        if isVisible {
            makePanelIfNeeded()
            panel?.orderFrontRegardless()
        } else {
            panel?.orderOut(nil)
        }
    }

    private func makePanelIfNeeded() {
        guard panel == nil, let model else { return }

        let root = OverlayView()
            .environment(model)
            .environment(self)
        let hosting = FirstMouseHostingView(rootView: AnyView(root))
        hosting.sizingOptions = [.minSize, .maxSize]   // window follows the SwiftUI size

        let panel = OverlayPanel()
        panel.contentView = hosting
        panel.ignoresMouseEvents = isLocked
        panel.layoutIfNeeded()

        let autosaveName = "EVEETAOverlay"
        if !panel.setFrameUsingName(autosaveName), let screen = NSScreen.main {
            let visible = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x: visible.maxX - panel.frame.width - 24, y: visible.maxY - 24))
        }
        panel.setFrameAutosaveName(autosaveName)
        self.panel = panel
    }
}

/// Borderless, transparent, non-activating panel that floats above all spaces,
/// including other apps' full-screen spaces.
final class OverlayPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 300, height: 140),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Lets clicks land on the HUD's controls without first activating the app.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Transparent area that moves its window when dragged.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}
}
