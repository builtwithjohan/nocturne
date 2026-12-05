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
    /// Shield level: the public level that appears over the lock screen. (macOS
    /// still hides shield-level windows during the actual password/Touch ID step.)
    static let lockLevel = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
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
        setLocked(Self.screenIsLocked())   // in case we launch while locked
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

    // Trust the lock/unlock notifications directly: at the instant the lock
    // notification fires, the session dictionary may not yet report "locked",
    // which previously dropped us back to the normal level and hid the overlay.
    @objc private func screenLocked() { setLocked(true) }
    @objc private func screenUnlocked() { setLocked(false) }

    /// Raise to shield level on lock (if opted in) so lyrics show over the lock
    /// screen; restore the normal level on unlock. Re-asserts shortly after,
    /// since the lock screen can finish appearing a beat later.
    private func setLocked(_ locked: Bool) {
        guard let p = panel else { return }
        let useLock = locked && settings.showOnLockScreen
        p.level = useLock ? OverlayPanel.lockLevel : OverlayPanel.normalLevel
        p.collectionBehavior = useLock
            ? [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle, .canJoinAllApplications]
            : [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.orderFrontRegardless()
        if useLock {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak p] in
                p?.level = OverlayPanel.lockLevel
                p?.orderFrontRegardless()
            }
        }
    }

    /// Trusts the real session lock state, not just the (spoofable) notification.
    private static func screenIsLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Int) == 1
    }
}
