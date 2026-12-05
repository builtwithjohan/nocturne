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
    /// Just above the shield window so we appear over the lock-screen wallpaper.
    /// (macOS may still hide us during the actual password / Touch ID step.)
    static let lockLevel = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
}

/// The real session lock state (polled; the distributed notification alone is
/// unreliable and can fail to fire).
enum ScreenLock {
    static func isLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Int) == 1
    }
}

/// Owns the overlay panel and keeps it covering the main screen.
@MainActor
final class OverlayController {
    private var panel: OverlayPanel?
    private let engine: LyricsEngine
    private let settings: Settings
    private var lockTimer: Timer?
    private var isLocked = false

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
        // Distributed notifications give a fast response…
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(lockChanged),
                       name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(lockChanged),
                       name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        // …but we also POLL the real lock state every second, because those
        // notifications are unreliable and sometimes never fire.
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.applyLockState() }
        }
        RunLoop.main.add(t, forMode: .common)
        lockTimer = t
        applyLockState()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        lockTimer?.invalidate(); lockTimer = nil
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func screensChanged() {
        guard let p = panel, let screen = NSScreen.main else { return }
        p.setFrame(screen.frame, display: true)
    }

    @objc private func lockChanged() { applyLockState() }

    /// Raise to shield level while locked (if opted in) so lyrics show over the
    /// lock screen; restore the normal level on unlock. Re-asserts front each
    /// tick while locked so nothing buries the overlay.
    private func applyLockState() {
        guard let p = panel else { return }
        let locked = ScreenLock.isLocked()
        let useLock = locked && settings.showOnLockScreen
        let level = useLock ? OverlayPanel.lockLevel : OverlayPanel.normalLevel
        if p.level != level { p.level = level }
        p.collectionBehavior = useLock
            ? [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle, .canJoinAllApplications]
            : [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        if useLock || locked != isLocked { p.orderFrontRegardless() }
        isLocked = locked
    }
}
