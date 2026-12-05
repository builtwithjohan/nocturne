import Foundation

/// A track we want lyrics for.
public struct TrackQuery: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let durationSec: Double

    public init(title: String, artist: String, album: String, durationSec: Double) {
        self.title = title
        self.artist = artist
        self.album = album
        self.durationSec = durationSec
    }

    /// Stable cache key independent of punctuation/case.
    public var cacheKey: String {
        func norm(_ s: String) -> String {
            s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: "-")
        }
        return "\(norm(artist))__\(norm(title))__\(Int(durationSec.rounded()))"
    }
}

public enum LyricsResult: Sendable {
    case synced(SyncedLyrics)
    case notFound
}

public protocol LyricsProvider: Sendable {
    func fetch(_ query: TrackQuery) async -> LyricsResult
}

/// Fetches synced lyrics from LRCLIB (https://lrclib.net), a free, open,
/// no-auth community lyrics database. Results are cached on disk.
///
/// LRCLIB returns line-level synced lyrics (LRC). When present, Nocturne parses
/// them and estimates per-word timing; a small number of entries also carry
/// `<...>` word tags, which Nocturne uses directly.
public final class LRCLIBProvider: LyricsProvider {
    private let session: URLSession
    private let cacheDir: URL
    private let userAgent: String

    public init(cacheDirectory: URL, userAgent: String = "Nocturne/0.1 (open-source lyrics overlay)") {
        self.cacheDir = cacheDirectory
        self.userAgent = userAgent
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    /// A lyrics payload plus how to parse it. `wsy` = LRCLIB word-sync YAML
    /// (real per-word timing); `lrc` = line-level LRC (words estimated).
    private struct Payload { let tag: String; let text: String }

    /// Outcome that distinguishes a definitive "no lyrics" from a transport error,
    /// so we only cache a miss when the server actually said so.
    private enum Outcome {
        case synced(Payload)
        case absent   // server answered, but no synced lyrics for this track
        case failed   // network/transport error — do not cache
    }

    public func fetch(_ query: TrackQuery) async -> LyricsResult {
        if let cached = readCache(query) {
            return cached.isEmpty ? .notFound : .synced(cached)
        }

        // 1) Exact get with duration (most accurate match).
        var sawFailure = false
        switch await getExact(query) {
        case .synced(let p):
            writeRawCache(query, p)
            return .synced(parse(p))
        case .failed:
            sawFailure = true
        case .absent:
            break
        }

        // 2) Fallback: search and take the best synced candidate.
        switch await searchBest(query) {
        case .synced(let p):
            writeRawCache(query, p)
            return .synced(parse(p))
        case .failed:
            sawFailure = true
        case .absent:
            break
        }

        // Only remember the miss if the server actually answered (no transport
        // error). Otherwise leave it uncached so we retry when back online.
        if !sawFailure { writeMiss(query) }
        return .notFound
    }

    private func parse(_ p: Payload) -> SyncedLyrics {
        if p.tag == "wsy", let s = WordSyncParser.parse(p.text) { return s }
        return LRCParser.parse(p.text)
    }

    // MARK: - Network

    private func getExact(_ q: TrackQuery) async -> Outcome {
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            .init(name: "artist_name", value: q.artist),
            .init(name: "track_name", value: q.title),
            .init(name: "album_name", value: q.album),
            .init(name: "duration", value: String(Int(q.durationSec.rounded()))),
        ]
        switch await get(comps.url) {
        case .failed: return .failed
        case .notFound: return .absent
        case .ok(let data):
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .absent
            }
            if let p = payload(from: obj) { return .synced(p) }
            return .absent
        }
    }

    private func searchBest(_ q: TrackQuery) async -> Outcome {
        var comps = URLComponents(string: "https://lrclib.net/api/search")!
        comps.queryItems = [
            .init(name: "track_name", value: q.title),
            .init(name: "artist_name", value: q.artist),
        ]
        let result = await get(comps.url)
        switch result {
        case .failed: return .failed
        case .notFound: return .absent
        case .ok(let data):
            guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return .absent
            }
            // Prefer the closest duration; among equals, word-sync beats line-sync.
            var best: (Payload, Double)? = nil
            for item in arr {
                guard let p = payload(from: item) else { continue }
                let dur = (item["duration"] as? Double) ?? (item["duration"] as? Int).map(Double.init) ?? 0
                let delta = abs(dur - q.durationSec)
                if best == nil || delta < best!.1 ||
                    (abs(delta - best!.1) < 0.5 && p.tag == "wsy" && best!.0.tag != "wsy") {
                    best = (p, delta)
                }
            }
            if let b = best { return .synced(b.0) }
            return .absent
        }
    }

    /// Extracts the best payload from an LRCLIB object: word-sync YAML if present,
    /// else line-level LRC.
    private func payload(from obj: [String: Any]) -> Payload? {
        if let wsy = obj["lyricsfile"] as? String, !wsy.isEmpty, wsy.contains("words:") {
            return Payload(tag: "wsy", text: wsy)
        }
        if let synced = obj["syncedLyrics"] as? String, !synced.isEmpty {
            return Payload(tag: "lrc", text: synced)
        }
        return nil
    }

    private enum HTTPResult { case ok(Data); case notFound; case failed }

    private func get(_ url: URL?) async -> HTTPResult {
        guard let url else { return .failed }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return .failed }
            if http.statusCode == 404 { return .notFound }
            guard (200..<300).contains(http.statusCode) else { return .failed }
            return .ok(data)
        } catch {
            return .failed
        }
    }

    // MARK: - Disk cache (LRC text, so we can re-parse if the parser improves)

    private func cacheURL(_ q: TrackQuery) -> URL {
        cacheDir.appendingPathComponent(q.cacheKey + ".lrc")
    }

    /// Cache format: first line is a tag (`wsy`, `lrc`, or `miss`), the rest is
    /// the original payload — so we can re-parse later if the parser improves.
    private func readCache(_ q: TrackQuery) -> SyncedLyrics? {
        let url = cacheURL(q)
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        guard let nl = raw.firstIndex(of: "\n") else { return nil }
        let tag = String(raw[raw.startIndex..<nl])
        let body = String(raw[raw.index(after: nl)...])
        switch tag {
        case "miss": return SyncedLyrics(lines: [], hasRealWordTiming: false)
        case "wsy": return WordSyncParser.parse(body) ?? LRCParser.parse(body)
        default: return LRCParser.parse(body)
        }
    }

    private func writeRawCache(_ q: TrackQuery, _ p: Payload) {
        try? "\(p.tag)\n\(p.text)".write(to: cacheURL(q), atomically: true, encoding: .utf8)
    }

    private func writeMiss(_ q: TrackQuery) {
        try? "miss\n".write(to: cacheURL(q), atomically: true, encoding: .utf8)
    }
}
