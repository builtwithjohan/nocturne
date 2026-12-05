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
        level = .screenSaver
        ignoresMouseEvents = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Normal floating level (above windows, below the lock screen).
    static let normalLevel = NSWindow.Level.screenSaver
    /// Shield level: the only public level that can appear over the lock screen.
    /// One below the shield so the password / Touch ID panel still renders above us.
    static let lockLevel = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) - 1)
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
        // Lock-screen handling uses distributed notifications (system-wide).
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(screenLocked),
                       name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(screenUnlocked),
                       name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        applyLevel()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func screensChanged() {
        guard let p = panel, let screen = NSScreen.main else { return }
        p.setFrame(screen.frame, display: true)
    }

    @objc private func screenLocked() { applyLevel() }
    @objc private func screenUnlocked() { applyLevel() }

    /// Raise to shield level while the screen is actually locked (and the user
    /// opted in), so lyrics show over the lock screen; otherwise the normal level.
    private func applyLevel() {
        guard let p = panel else { return }
        let locked = settings.showOnLockScreen && Self.screenIsLocked()
        p.level = locked ? OverlayPanel.lockLevel : OverlayPanel.normalLevel
        if locked {
            // Needed so the panel joins the lock screen across apps/spaces.
            p.collectionBehavior = [.canJoinAllSpaces, .stationary,
                                    .fullScreenAuxiliary, .ignoresCycle, .canJoinAllApplications]
        }
        p.orderFrontRegardless()
    }

    /// Trusts the real session lock state, not just the (spoofable) notification.
    private static func screenIsLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Int) == 1
    }
}
