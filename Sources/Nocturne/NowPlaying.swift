import AppKit
import NocturneCore

enum PlayerSource: String {
    case spotify = "Spotify"
    case appleMusic = "Apple Music"

    var bundleID: String {
        switch self {
        case .spotify: return "com.spotify.client"
        case .appleMusic: return "com.apple.Music"
        }
    }

    /// The AppleScript application specifier.
    var scriptTarget: String {
        switch self {
        case .spotify: return "application id \"com.spotify.client\""
        case .appleMusic: return "application id \"com.apple.Music\""
        }
    }
}

struct NowPlaying: Equatable {
    var source: PlayerSource
    var title: String
    var artist: String
    var album: String
    var durationSec: Double
    var positionSec: Double
    var isPlaying: Bool
    var artworkURL: String? = nil

    /// Identity of the track for change detection (position excluded).
    var trackKey: String { "\(source.rawValue)|\(title)|\(artist)|\(album)|\(Int(durationSec.rounded()))" }

    var query: TrackQuery {
        TrackQuery(title: title, artist: artist, album: album, durationSec: durationSec)
    }
}

/// The result of one read of the players.
enum PlayerSnapshot: Equatable {
    case playing(NowPlaying)
    case paused(NowPlaying)
    case noApp            // neither player running
    case needsPermission // Automation permission not granted
    case idle            // app(s) running but nothing loaded / stopped
}

/// Reads the current track from Spotify and Apple Music via Apple Events.
/// Only scripts an app that is already running (addressing one by name would
/// otherwise launch it). Immutable, so safe to use from a background queue.
final class NowPlayingReader: @unchecked Sendable {

    private let unit = Character(UnicodeScalar(31)!) // ASCII Unit Separator
    // Compiled once per source and reused (only touched on the serial poll queue).
    private var compiled: [PlayerSource: NSAppleScript] = [:]

    /// Reads both players and returns the best snapshot (a playing app wins).
    func snapshot() -> PlayerSnapshot {
        let running = runningSources()
        guard !running.isEmpty else { return .noApp }

        var sawPermissionError = false
        var paused: NowPlaying? = nil

        for source in running {
            switch readOne(source) {
            case .playing(let np):
                return .playing(np)         // prefer a playing source immediately
            case .paused(let np):
                if paused == nil { paused = np }
            case .needsPermission:
                sawPermissionError = true
            case .noApp, .idle:
                break
            }
        }

        if let p = paused { return .paused(p) }
        if sawPermissionError { return .needsPermission }
        return .idle
    }

    private func runningSources() -> [PlayerSource] {
        let ids = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var out: [PlayerSource] = []
        if ids.contains(PlayerSource.spotify.bundleID) { out.append(.spotify) }
        if ids.contains(PlayerSource.appleMusic.bundleID) { out.append(.appleMusic) }
        return out
    }

    private func scriptSource(_ source: PlayerSource) -> String {
        let u = "(ASCII character 31)"
        // Spotify exposes an artwork URL; Apple Music's artwork is binary, so skip it.
        let artLine = source == .spotify
            ? "try\n                    set theArt to (artwork url of t) as text\n                on error\n                    set theArt to \"\"\n                end try"
            : "set theArt to \"\""
        // duration: Spotify = ms, Music = seconds. player position: seconds for both.
        return """
        tell \(source.scriptTarget)
            try
                set ps to player state as text
            on error
                return "NOACCESS"
            end try
            if ps is "stopped" then return "IDLE"
            try
                set t to current track
                set theName to (name of t) as text
                set theArtist to (artist of t) as text
                set theAlbum to (album of t) as text
                set theDur to (duration of t) as text
                set thePos to (player position) as text
                \(artLine)
                return theName & \(u) & theArtist & \(u) & theAlbum & \(u) & theDur & \(u) & thePos & \(u) & ps & \(u) & theArt
            on error
                return "IDLE"
            end try
        end tell
        """
    }

    private func script(for source: PlayerSource) -> NSAppleScript? {
        if let s = compiled[source] { return s }
        let s = NSAppleScript(source: scriptSource(source))
        _ = s?.compileAndReturnError(nil)
        compiled[source] = s
        return s
    }

    private func readOne(_ source: PlayerSource) -> PlayerSnapshot {
        guard let apple = script(for: source) else { return .idle }
        var errInfo: NSDictionary?
        let result = apple.executeAndReturnError(&errInfo)

        if let err = errInfo {
            let code = (err[NSAppleScript.errorNumber] as? Int) ?? 0
            // -1743: not authorized (TCC). -600: app not running.
            if code == -1743 || code == -1744 { return .needsPermission }
            return .idle
        }

        guard let out = result.stringValue else { return .idle }
        if out == "NOACCESS" { return .needsPermission }
        if out == "IDLE" { return .idle }

        let fields = out.split(separator: unit, omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 6 else { return .idle }

        // Reals come back using the locale's decimal separator; normalize to '.'.
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let title = fields[0]
        let artist = fields[1]
        let album = fields[2]
        let rawDur = num(fields[3])
        let pos = num(fields[4])
        let state = fields[5].lowercased()
        let art = fields.count > 6 ? fields[6].trimmingCharacters(in: .whitespaces) : ""

        let durSec = source == .spotify ? rawDur / 1000.0 : rawDur
        guard !title.isEmpty, durSec > 0 else { return .idle }

        let np = NowPlaying(
            source: source, title: title, artist: artist, album: album,
            durationSec: durSec, positionSec: pos, isPlaying: state == "playing",
            artworkURL: art.hasPrefix("http") ? art : nil
        )
        return state == "playing" ? .playing(np) : .paused(np)
    }
}
