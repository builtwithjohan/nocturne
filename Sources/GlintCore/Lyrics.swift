import Foundation

/// A single word with its own start/end time, in seconds from the start of the track.
public struct LyricWord: Equatable, Sendable {
    public let text: String
    public let start: Double
    public let end: Double

    public init(text: String, start: Double, end: Double) {
        self.text = text
        self.start = start
        self.end = end
    }
}

/// A line of lyrics: a start time plus the words that make it up.
public struct LyricLine: Equatable, Sendable {
    public let start: Double
    public let words: [LyricWord]

    public init(start: Double, words: [LyricWord]) {
        self.start = start
        self.words = words
    }

    /// The plain text of the line.
    public var text: String {
        words.map(\.text).joined(separator: " ")
    }

    /// When the line ends: the end of its last word.
    public var end: Double {
        words.last?.end ?? start
    }
}

/// A full set of synced lyrics for one track.
public struct SyncedLyrics: Equatable, Sendable {
    public let lines: [LyricLine]
    /// True when the per-word times came from real `<mm:ss.xx>` tags,
    /// false when they were estimated by spreading a line across its words.
    public let hasRealWordTiming: Bool

    public init(lines: [LyricLine], hasRealWordTiming: Bool) {
        self.lines = lines
        self.hasRealWordTiming = hasRealWordTiming
    }

    public var isEmpty: Bool { lines.isEmpty }

    /// Index of the line active at `time`, or nil if before the first line.
    public func lineIndex(at time: Double) -> Int? {
        guard let first = lines.first, time >= first.start else { return nil }
        var lo = 0
        var hi = lines.count - 1
        var result = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].start <= time {
                result = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return result
    }
}
