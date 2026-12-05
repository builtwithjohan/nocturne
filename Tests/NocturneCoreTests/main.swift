import Foundation
import NocturneCore

// Minimal assertion harness (XCTest is unavailable without full Xcode).
var failures = 0
var checks = 0

func expect(_ cond: Bool, _ msg: String, file: StaticString = #file, line: UInt = #line) {
    checks += 1
    if !cond {
        failures += 1
        FileHandle.standardError.write(Data("  ✗ FAIL: \(msg)  (\(file):\(line))\n".utf8))
    }
}

func expectClose(_ a: Double, _ b: Double, _ tol: Double = 0.001, _ msg: String,
                 file: StaticString = #file, line: UInt = #line) {
    expect(abs(a - b) <= tol, "\(msg) — expected \(b), got \(a)", file: file, line: line)
}

func group(_ name: String, _ body: () -> Void) {
    print("• \(name)")
    body()
}

// MARK: - Time parsing

group("timeSeconds") {
    expectClose(LRCParser.timeSeconds("00:17.20") ?? -1, 17.20, 0.001, "mm:ss.xx")
    expectClose(LRCParser.timeSeconds("01:05") ?? -1, 65.0, 0.001, "mm:ss")
    expectClose(LRCParser.timeSeconds("1:02:03.5") ?? -1, 3723.5, 0.001, "hh:mm:ss.xx")
    expect(LRCParser.timeSeconds("nope") == nil, "garbage rejected")
    expect(LRCParser.timeSeconds("12") == nil, "single component rejected")
}

// MARK: - Plain LRC → estimated word timing

group("plain line → words") {
    let s = LRCParser.parse("[00:10.00]Hey there world\n[00:14.00]next line")
    expect(!s.hasRealWordTiming, "no real word timing")
    expect(s.lines.count == 2, "two lines")
    let first = s.lines[0]
    expectClose(first.start, 10.0, 0.001, "line start")
    expect(first.words.map(\.text) == ["Hey", "there", "world"], "split into words")
    expectClose(first.words.first!.start, 10.0, 0.001, "first word at line start")
    var contiguous = true
    for (a, b) in zip(first.words, first.words.dropFirst()) {
        if abs(a.end - b.start) > 0.001 || !(a.start < a.end) { contiguous = false }
    }
    expect(contiguous, "words contiguous & monotonic")
    expect(first.words.last!.end <= 14.0 + 0.001, "bounded by next line")
}

// MARK: - Enhanced LRC word tags

group("enhanced word tags") {
    let s = LRCParser.parse("[00:17.20]<00:17.20>Hey <00:17.50>there <00:18.00>world")
    expect(s.hasRealWordTiming, "real word timing detected")
    expect(s.lines.count == 1, "one line")
    let w = s.lines[0].words
    expect(w.map(\.text) == ["Hey", "there", "world"], "words parsed")
    expectClose(w[0].start, 17.20, 0.001, "word0 start")
    expectClose(w[1].start, 17.50, 0.001, "word1 start")
    expectClose(w[2].start, 18.00, 0.001, "word2 start")
    expectClose(w[0].end, 17.50, 0.001, "word0 ends at word1 start")
    expectClose(w[1].end, 18.00, 0.001, "word1 ends at word2 start")
}

group("metadata ignored") {
    let s = LRCParser.parse("[ar:Some Artist]\n[ti:Some Title]\n[00:05.00]real line")
    expect(s.lines.count == 1, "only the timed line kept")
    expect(s.lines[0].words.map(\.text) == ["real", "line"], "words ok")
}

group("multiple timestamps per line") {
    let s = LRCParser.parse("[00:05.00][00:35.00]chorus words")
    expect(s.lines.count == 2, "expands to two lines")
    expectClose(s.lines[0].start, 5.0, 0.001, "first")
    expectClose(s.lines[1].start, 35.0, 0.001, "second")
    expect(s.lines[0].text == "chorus words", "text preserved")
}

group("lineIndex lookup") {
    let s = LRCParser.parse("[00:10.00]one\n[00:20.00]two\n[00:30.00]three")
    expect(s.lineIndex(at: 5) == nil, "before first → nil")
    expect(s.lineIndex(at: 10) == 0, "at first")
    expect(s.lineIndex(at: 19.9) == 0, "still first")
    expect(s.lineIndex(at: 20) == 1, "second")
    expect(s.lineIndex(at: 999) == 2, "clamps to last")
}

group("blank timed line preserved") {
    let s = LRCParser.parse("[00:10.00]words\n[00:14.00]\n[00:20.00]more")
    expect(s.lines.count == 3, "three lines incl. blank")
    expect(s.lines[1].words.isEmpty, "middle line blank")
}

// MARK: - PlaybackClock

group("clock interpolates while playing") {
    let c = PlaybackClock()
    c.update(position: 10, isPlaying: true, now: 100)
    expectClose(c.currentTime(now: 100), 10, 0.001, "t0")
    expectClose(c.currentTime(now: 100.5), 10.5, 0.001, "t+0.5")
    expectClose(c.currentTime(now: 101), 11, 0.001, "t+1")
}

group("clock ignores small jitter") {
    let c = PlaybackClock()
    c.update(position: 10, isPlaying: true, now: 100)
    c.update(position: 10.9, isPlaying: true, now: 101)
    expectClose(c.currentTime(now: 101), 11, 0.001, "keeps smooth interpolation")
}

group("clock snaps on seek") {
    let c = PlaybackClock()
    c.update(position: 10, isPlaying: true, now: 100)
    c.update(position: 41, isPlaying: true, now: 101)
    expectClose(c.currentTime(now: 101), 41, 0.001, "snapped")
    expectClose(c.currentTime(now: 102), 42, 0.001, "advances from snap")
}

group("clock freezes when paused") {
    let c = PlaybackClock()
    c.update(position: 20, isPlaying: true, now: 100)
    c.update(position: 20.5, isPlaying: false, now: 100.5)
    expectClose(c.currentTime(now: 105), 20.5, 0.001, "frozen while paused")
    c.update(position: 20.5, isPlaying: true, now: 106)
    expectClose(c.currentTime(now: 107), 21.5, 0.001, "resumes")
}

// MARK: - WordSyncParser (LRCLIB word-sync YAML, real fixture shape)

group("word-sync YAML parsing") {
    let yaml = """
    version: '1.0'
    metadata:
      title: Yellow
      artist: Coldplay
    lines:
    - text: Look at the stars
      start_ms: 33370
      end_ms: 34667
      words:
      - text: 'Look '
        start_ms: 33370
      - text: 'at '
        start_ms: 33803
      - text: 'the '
        start_ms: 33944
      - text: stars
        start_ms: 34152
    - text: Look how they shine for you
      start_ms: 36160
      end_ms: 38588
      words:
      - text: 'Look '
        start_ms: 36160
      - text: you
        start_ms: 37282
    plain: |
      Look at the stars
      Look how they shine for you
    """
    guard let s = WordSyncParser.parse(yaml) else {
        expect(false, "parser returned nil"); return
    }
    expect(s.hasRealWordTiming, "real word timing")
    expect(s.lines.count == 2, "two lines (plain block excluded)")
    expectClose(s.lines[0].start, 33.370, 0.001, "line0 start")
    expect(s.lines[0].words.map(\.text) == ["Look", "at", "the", "stars"], "line0 words")
    expectClose(s.lines[0].words[0].start, 33.370, 0.001, "word0 start")
    expectClose(s.lines[0].words[1].start, 33.803, 0.001, "word1 start")
    expectClose(s.lines[0].words[0].end, 33.803, 0.001, "word0 ends at word1 start")
    expectClose(s.lines[0].words.last!.end, 34.667, 0.001, "last word ends at line end_ms")
    expectClose(s.lines[1].start, 36.160, 0.001, "line1 start")
    expect(s.lines[1].words.map(\.text) == ["Look", "you"], "line1 words")
}

group("constellation catalog") {
    // Picks a constellation with exactly the requested star count.
    for n in 3...8 {
        if let c = ConstellationCatalog.pick(wordCount: n, seed: 0) {
            expect(c.stars.count == n, "count \(n) → \(c.name) has \(c.stars.count) stars")
            let valid = c.edges.allSatisfy { $0.a >= 0 && $0.a < n && $0.b >= 0 && $0.b < n }
            expect(valid, "\(c.name) edges reference valid stars")
        } else {
            expect(false, "no constellation for \(n) words")
        }
    }
    expect(ConstellationCatalog.pick(wordCount: 99, seed: 0) == nil, "no shape for huge lines")
}

// Optional live end-to-end check against LRCLIB:  NOCTURNE_LIVE=1 swift run NocturneCoreTests
if ProcessInfo.processInfo.environment["NOCTURNE_LIVE"] == "1" {
    print("• LIVE LRCLIB fetch")
    let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("nocturne-live-\(UUID().uuidString)")
    let provider = LRCLIBProvider(cacheDirectory: tmp)
    let sem = DispatchSemaphore(value: 0)
    var line = "?"
    Task {
        let r = await provider.fetch(TrackQuery(title: "Yellow", artist: "Coldplay",
                                                album: "Parachutes", durationSec: 267))
        switch r {
        case .synced(let s):
            line = "\(s.lines.count) lines, timing=" + (s.hasRealWordTiming ? "WORD-LEVEL ✓" : "line-level")
            if let w = s.lines.first?.words.first { line += ", first word=\"\(w.text)\" @\(String(format: "%.2f", w.start))s" }
        case .notFound: line = "notFound"
        }
        sem.signal()
    }
    sem.wait()
    print("   Yellow → \(line)")
}

print("\n\(checks - failures)/\(checks) checks passed")
if failures > 0 {
    FileHandle.standardError.write(Data("\(failures) FAILURES\n".utf8))
    exit(1)
}
print("ALL PASS")
