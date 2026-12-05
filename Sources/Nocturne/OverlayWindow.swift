import AppKit
import SwiftUI

/// A transparent, click-through panel that sits above normal windows on every
/// Space and never takes keyboard focus.
final class OverlayPanel: NSPanel {
    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver          // floats above normal windows, below the login/lock UI
        ignoresMouseEvents = true     // fully click-through
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Owns the overlay panel and keeps it covering the main screen.
@MainActor
final class OverlayController {
    private var panel: OverlayPanel?
    private let engine: LyricsEngine
    private let settings: Settings

    init(engine: LyricsEngine, settings: Settings) {
        self.engine = engine
        self.settings = settings
    }

    func show() {
        guard panel == nil, let screen = NSScreen.main else { return }
        let p = OverlayPanel(screen: screen)
        let root = OverlayView()
            .environmentObject(engine)
            .environmentObject(settings)
        let host = NSHostingView(rootView: root)
        host.frame = screen.frame
        // Let clicks fall through the hosting view too.
        p.contentView = host
        p.setFrame(screen.frame, display: true)
        p.orderFrontRegardless()
        panel = p

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func screensChanged() {
        guard let p = panel, let screen = NSScreen.main else { return }
        p.setFrame(screen.frame, display: true)
    }
}
