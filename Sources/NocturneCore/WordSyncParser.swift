import Foundation

/// Parses LRCLIB's word-synced `lyricsfile` payload — a small, regular YAML
/// document with real per-word `start_ms` times:
///
///     lines:
///     - text: Look at the stars
///       start_ms: 33370
///       end_ms: 34667
///       words:
///       - text: 'Look '
///         start_ms: 33370
///       - text: stars
///         start_ms: 34152
///
/// This gives true word-level timing (not estimated). A word's end is the next
/// word's start, and the last word ends at the line's `end_ms`.
public enum WordSyncParser {

    public static func parse(_ yaml: String) -> SyncedLyrics? {
        var lines: [LyricLine] = []

        struct PendingWord { var text: String; var start: Double }
        struct PendingLine {
            var start: Double? = nil
            var end: Double? = nil
            var words: [PendingWord] = []
        }

        var inLines = false
        var cur: PendingLine? = nil

        func finish(_ line: PendingLine?) {
            guard let line, let start = line.start, !line.words.isEmpty else {
                // A timed line with no words (instrumental) still gets a marker.
                if let line, let start = line.start {
                    lines.append(LyricLine(start: start, words: []))
                }
                return
            }
            let lineEnd = line.end ?? (line.words.last!.start + 3)
            var built: [LyricWord] = []
            for (i, w) in line.words.enumerated() {
                let end = (i + 1 < line.words.count) ? line.words[i + 1].start : lineEnd
                built.append(LyricWord(text: w.text.trimmingCharacters(in: .whitespaces),
                                       start: w.start, end: max(w.start, end)))
            }
            lines.append(LyricLine(start: start, words: built))
        }

        for rawLine in yaml.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let line = String(rawLine)
            let indent = line.prefix { $0 == " " }.count
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if indent == 0 {
                if trimmed == "lines:" { inLines = true; continue }
                // Any other top-level key (e.g. `plain:`, `metadata:`) ends lines.
                if inLines && !trimmed.hasPrefix("- ") { finish(cur); cur = nil; inLines = false; continue }
            }
            guard inLines else { continue }

            let isItem = trimmed.hasPrefix("- ")
            let body = isItem ? String(trimmed.dropFirst(2)) : trimmed

            if indent == 0 && isItem {
                // New line entry.
                finish(cur)
                cur = PendingLine()
                if let v = value(afterKey: "text", in: body) { _ = v } // text optional; words carry it
            } else if indent == 2 && isItem {
                // New word entry.
                if let t = value(afterKey: "text", in: body) {
                    cur?.words.append(PendingWord(text: t, start: 0))
                }
            } else if indent == 2 {
                if let n = intValue(afterKey: "start_ms", in: body) { cur?.start = Double(n) / 1000 }
                else if let n = intValue(afterKey: "end_ms", in: body) { cur?.end = Double(n) / 1000 }
                // `words:` marker ignored.
            } else if indent == 4 {
                if let n = intValue(afterKey: "start_ms", in: body), cur != nil, !(cur!.words.isEmpty) {
                    cur!.words[cur!.words.count - 1].start = Double(n) / 1000
                }
            }
        }
        finish(cur)

        guard !lines.isEmpty else { return nil }
        return SyncedLyrics(lines: lines.sorted { $0.start < $1.start }, hasRealWordTiming: true)
    }

    // MARK: - tiny value extractors

    private static func value(afterKey key: String, in s: String) -> String? {
        guard s.hasPrefix(key + ":") else { return nil }
        var v = String(s.dropFirst(key.count + 1)).trimmingCharacters(in: .whitespaces)
        // Unwrap YAML single-quoted scalars, unescaping doubled quotes.
        if v.hasPrefix("'") && v.hasSuffix("'") && v.count >= 2 {
            v = String(v.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        } else if v.hasPrefix("\"") && v.hasSuffix("\"") && v.count >= 2 {
            v = String(v.dropFirst().dropLast())
        }
        return v
    }

    private static func intValue(afterKey key: String, in s: String) -> Int? {
        guard let v = value(afterKey: key, in: s) else { return nil }
        return Int(v)
    }
}
