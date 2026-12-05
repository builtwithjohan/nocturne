import Foundation

/// Parses LRC and Enhanced-LRC lyric text into timed lines and words.
///
/// Supports:
///  - Plain synced LRC:      `[00:17.20]Hey there world`
///  - Enhanced (word) LRC:   `[00:17.20]<00:17.20>Hey <00:17.50>there <00:18.00>world`
///
/// When a line has no `<...>` word tags, the line's duration is spread across
/// its words weighted by character count, so playback still lights one word at
/// a time (estimated timing).
public enum LRCParser {

    /// Default seconds to hold the final line's last word before the track's end
    /// when we have no better information.
    private static let trailingLineDuration: Double = 4.0
    /// Cap so an estimated last word never hangs across a long instrumental gap.
    private static let maxEstimatedWordHold: Double = 6.0

    public static func parse(_ raw: String) -> SyncedLyrics {
        var parsed: [(start: Double, words: [(String, Double?)])] = []

        for rawLine in raw.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let line = String(rawLine)
            // A line may carry several leading timestamps: [t1][t2]text
            let (stamps, remainder) = leadingTimestamps(in: line)
            guard !stamps.isEmpty else { continue }
            let words = parseWords(remainder)
            guard !words.isEmpty else {
                // Timed but empty (e.g. an instrumental marker). Keep as a blank
                // line so the display can clear during the gap.
                for s in stamps { parsed.append((s, [])) }
                continue
            }
            for s in stamps { parsed.append((s, words)) }
        }

        parsed.sort { $0.start < $1.start }

        let anyWordTags = parsed.contains { entry in entry.words.contains { $0.1 != nil } }

        var lines: [LyricLine] = []
        for (i, entry) in parsed.enumerated() {
            let lineEnd = (i + 1 < parsed.count) ? parsed[i + 1].start : entry.start + trailingLineDuration
            let built = buildLine(start: entry.start, lineEnd: lineEnd, words: entry.words)
            lines.append(built)
        }

        return SyncedLyrics(lines: lines, hasRealWordTiming: anyWordTags)
    }

    // MARK: - Line building

    private static func buildLine(start: Double, lineEnd: Double, words: [(String, Double?)]) -> LyricLine {
        if words.isEmpty {
            return LyricLine(start: start, words: [])
        }

        // If every word has a real start time, use them directly.
        let haveAllTags = words.allSatisfy { $0.1 != nil }
        if haveAllTags {
            var out: [LyricWord] = []
            for (idx, w) in words.enumerated() {
                let ws = w.1!
                let we = (idx + 1 < words.count) ? (words[idx + 1].1 ?? lineEnd) : lineEnd
                out.append(LyricWord(text: w.0, start: ws, end: max(ws, we)))
            }
            return LyricLine(start: start, words: out)
        }

        // Estimate: spread [start, lineEnd] across words weighted by character count.
        let span = max(0.001, min(lineEnd, start + maxEstimatedWordHold * Double(words.count)) - start)
        let weights = words.map { Double(max(1, $0.0.count)) }
        let total = weights.reduce(0, +)
        var cursor = start
        var out: [LyricWord] = []
        for (idx, w) in words.enumerated() {
            let frac = weights[idx] / total
            var dur = span * frac
            if idx == words.count - 1 {
                dur = min(dur, maxEstimatedWordHold)
            }
            let wStart = cursor
            let wEnd = wStart + dur
            out.append(LyricWord(text: w.0, start: wStart, end: wEnd))
            cursor = wEnd
        }
        return LyricLine(start: start, words: out)
    }

    // MARK: - Tokenizing

    /// Extracts leading `[mm:ss.xx]` timestamps. Returns the parsed seconds and
    /// the remaining text after them. Ignores ID tags like `[ar:...]`.
    private static func leadingTimestamps(in line: String) -> (stamps: [Double], remainder: String) {
        var stamps: [Double] = []
        var rest = Substring(line)
        while rest.first == "[" {
            guard let close = rest.firstIndex(of: "]") else { break }
            let inner = rest[rest.index(after: rest.startIndex)..<close]
            if let t = timeSeconds(String(inner)) {
                stamps.append(t)
                rest = rest[rest.index(after: close)...]
            } else {
                // Metadata tag (e.g. [ar:Artist]); stop treating as timestamps.
                break
            }
        }
        return (stamps, String(rest))
    }

    /// Parses the body of a line into words, honoring `<mm:ss.xx>` word tags.
    private static func parseWords(_ text: String) -> [(String, Double?)] {
        var result: [(String, Double?)] = []
        var i = text.startIndex
        var pendingTime: Double? = nil
        var buffer = ""

        func flush() {
            let trimmed = buffer.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                // A chunk between two tags may itself be several space-separated
                // words; only the first inherits the tag time.
                let pieces = trimmed.split(separator: " ").map(String.init)
                for (idx, p) in pieces.enumerated() {
                    result.append((p, idx == 0 ? pendingTime : nil))
                }
            }
            buffer = ""
            pendingTime = nil
        }

        while i < text.endIndex {
            if text[i] == "<", let close = text[i...].firstIndex(of: ">") {
                let inner = text[text.index(after: i)..<close]
                if let t = timeSeconds(String(inner)) {
                    flush()
                    pendingTime = t
                    i = text.index(after: close)
                    continue
                }
            }
            buffer.append(text[i])
            i = text.index(after: i)
        }
        flush()
        return result
    }

    /// Parses `mm:ss.xx`, `mm:ss`, or `hh:mm:ss.xx` into seconds.
    public static func timeSeconds(_ s: String) -> Double? {
        let parts = s.split(separator: ":")
        guard parts.count >= 2, parts.count <= 3 else { return nil }
        var seconds = 0.0
        for part in parts {
            guard let v = Double(part) else { return nil }
            seconds = seconds * 60.0 + v
        }
        return seconds
    }
}
