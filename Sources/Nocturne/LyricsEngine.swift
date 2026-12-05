import AppKit
import SwiftUI
import NocturneCore

/// State shown in the menu-bar status checklist.
struct StatusInfo: Equatable {
    var playerRunning = false
    var source: String? = nil
    var permissionOK = true
    var trackSeen = false
    var isPlaying = false
    var lyricsFound = false
    var realTiming = false
    var fetching = false
}

/// Orchestrates: poll players → drive the clock → fetch lyrics → expose a
/// smooth per-frame time for the overlay to highlight from.
@MainActor
final class LyricsEngine: ObservableObject {
    static let shared = LyricsEngine()

    @Published private(set) var lyrics: SyncedLyrics? = nil
    @Published private(set) var track: NowPlaying? = nil
    @Published private(set) var status = StatusInfo()

    /// Preview on a built-in track — no music app needed (like Verci's preview).
    @Published var demoMode = false {
        didSet { demoMode ? startDemo() : stopDemo() }
    }
    private var demoAnchor: Double = 0
    private let demoLoop: Double = 10.0
    private lazy var demoLyrics: SyncedLyrics = LRCParser.parse("""
    [00:00.00]<00:00.00>Watch <00:00.45>the <00:00.80>words <00:01.25>light <00:01.75>up
    [00:02.40]<00:02.40>one <00:02.80>word <00:03.20>at <00:03.50>a <00:03.80>time
    [00:04.60]<00:04.60>synced <00:05.10>to <00:05.40>the <00:05.80>moment
    [00:07.00]<00:07.00>each <00:07.40>word <00:07.80>is <00:08.10>sung
    """)

    private let reader = NowPlayingReader()
    private let clock = PlaybackClock()
    private let provider: LyricsProvider
    private let settings = Settings.shared

    private var pollTimer: Timer?
    private let pollQueue = DispatchQueue(label: "nocturne.poll")
    private var polling = false

    private var currentTrackKey: String? = nil
    private var fetchTask: Task<Void, Never>? = nil

    private init() {
        let cacheDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nocturne/LyricsCache", isDirectory: true)
        provider = LRCLIBProvider(cacheDirectory: cacheDir)
    }

    func start() {
        pollOnce()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollOnce() }
        }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        fetchTask?.cancel()
    }

    /// Time used by the overlay for highlighting: smooth clock + user nudge.
    func displayTime() -> Double {
        if demoMode {
            return (PlaybackClock.monotonicNow() - demoAnchor).truncatingRemainder(dividingBy: demoLoop)
        }
        return clock.currentTime() + settings.nudge
    }

    /// True when there is something worth drawing right now.
    var shouldShow: Bool {
        if demoMode { return settings.enabled }
        guard settings.enabled, let track, lyrics != nil else { return false }
        return track.isPlaying || settings.showWhenPaused
    }

    private func startDemo() {
        fetchTask?.cancel(); fetchTask = nil
        demoAnchor = PlaybackClock.monotonicNow()
        lyrics = demoLyrics
        track = NowPlaying(source: .spotify, title: "Preview", artist: "Nocturne",
                           album: "", durationSec: demoLoop, positionSec: 0, isPlaying: true)
    }

    private func stopDemo() {
        currentTrackKey = nil
        lyrics = nil
        track = nil
        pollOnce()
    }

    // MARK: - Polling

    private func pollOnce() {
        guard !demoMode else { return }
        guard !polling else { return }
        polling = true
        pollQueue.async { [weak self, reader] in
            let snap = reader.snapshot()
            DispatchQueue.main.async { [weak self] in
                self?.apply(snap)
                self?.polling = false
            }
            _ = self // keep capture explicit; avoids implicit strong capture
        }
    }

    private func apply(_ snap: PlayerSnapshot) {
        // While the screen is locked, reading the player via Apple Events can
        // fail or return idle; don't blank the lyrics — keep showing the last
        // track so they stay on the lock screen.
        if ScreenLock.isLocked() {
            switch snap {
            case .playing(let np), .paused(let np):
                clock.update(position: np.positionSec, isPlaying: np.isPlaying)
                setTrack(np)
            default:
                break   // keep current track/lyrics frozen
            }
            return
        }

        var s = StatusInfo()
        switch snap {
        case .noApp:
            s.playerRunning = false
            clock.reset()
            setTrack(nil)
        case .needsPermission:
            s.playerRunning = true
            s.permissionOK = false
            clock.reset()
            setTrack(nil)
        case .idle:
            s.playerRunning = true
            clock.reset()
            setTrack(nil)
        case .playing(let np), .paused(let np):
            s.playerRunning = true
            s.source = np.source.rawValue
            s.trackSeen = true
            s.isPlaying = np.isPlaying
            clock.update(position: np.positionSec, isPlaying: np.isPlaying)
            setTrack(np)
            if let ly = lyrics {
                s.lyricsFound = !ly.isEmpty
                s.realTiming = ly.hasRealWordTiming
            }
            s.fetching = (fetchTask != nil && currentTrackKey == np.trackKey && lyrics == nil)
        }
        if status != s { status = s }
    }

    private func setTrack(_ np: NowPlaying?) {
        if np?.trackKey == currentTrackKey {
            // Same track: just refresh position-bearing fields.
            if let np { track = np }
            return
        }
        currentTrackKey = np?.trackKey
        track = np
        lyrics = nil
        fetchTask?.cancel()
        fetchTask = nil
        guard let np else { return }

        let key = np.trackKey
        let query = np.query
        fetchTask = Task { [weak self, provider] in
            let result = await provider.fetch(query)
            await MainActor.run {
                guard let self, self.currentTrackKey == key else { return }
                switch result {
                case .synced(let ly): self.lyrics = ly
                case .notFound: self.lyrics = SyncedLyrics(lines: [], hasRealWordTiming: false)
                }
                self.fetchTask = nil
            }
        }
    }
}
