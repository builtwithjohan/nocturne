import SwiftUI
import NocturneCore

/// Soft 0→1 ease used for every word so nothing pops in hard.
private func smoothstep(_ x: Double) -> Double {
    let t = min(1, max(0, x))
    return t * t * (3 - 2 * t)
}

/// (r,g,b) in 0...1 from a #RRGGBB string.
private func rgb(_ hex: String) -> (Double, Double, Double) {
    let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
    var v: UInt64 = 0
    Scanner(string: s).scanHexInt64(&v)
    guard s.count == 6 else { return (1, 1, 1) }
    return (Double((v & 0xFF0000) >> 16) / 255,
            Double((v & 0x00FF00) >> 8) / 255,
            Double(v & 0x0000FF) / 255)
}

/// Linear blend between two hex colors (no macOS 15 Color.mix needed).
private func blend(_ a: String, _ b: String, _ amount: Double) -> Color {
    let (ar, ag, ab) = rgb(a)
    let (br, bg, bb) = rgb(b)
    let t = min(1, max(0, amount))
    return Color(red: ar + (br - ar) * t, green: ag + (bg - ag) * t, blue: ab + (bb - ab) * t)
}

/// How a single word should look at `time`, given a small ramp around its start.
private struct WordLook {
    var opacity: Double
    var yOffset: Double
    var scale: Double
    var blur: Double
}

private func look(for word: LyricWord, at time: Double,
                  dim: Double, ramp: Double = 0.22) -> WordLook {
    // p ramps from 0 to 1 across a short window centered just before the word.
    let p = smoothstep((time - (word.start - ramp * 0.35)) / ramp)
    return WordLook(
        opacity: dim + (1 - dim) * p,
        yOffset: (1 - p) * 7,
        scale: 0.975 + 0.025 * p,
        blur: (1 - p) * 2.2
    )
}

struct OverlayView: View {
    @EnvironmentObject var engine: LyricsEngine
    @EnvironmentObject var settings: Settings

    var body: some View {
        GeometryReader { geo in
            // The lyrics live in a bounded band, never the whole screen, so the
            // overlay doesn't visually cover other windows. It's also fully
            // click-through (the window ignores mouse events).
            let boxW = min(max(360, geo.size.width - 160), 1000)
            // Steady frame cadence while showing; fully paused when idle so an
            // empty overlay costs no CPU.
            TimelineView(.animation(minimumInterval: nil, paused: !engine.shouldShow)) { _ in
                content
                    .frame(width: boxW, alignment: .center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                    .padding(.horizontal, 60)
                    .padding(.vertical, 80)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }

    private var alignment: Alignment {
        switch settings.anchor {
        case .top: return .top
        case .center: return .center
        case .bottom: return .bottom
        }
    }

    @ViewBuilder private var content: some View {
        if engine.shouldShow, let lyrics = engine.lyrics, !lyrics.isEmpty {
            let time = engine.displayTime()
            let idx = lyrics.lineIndex(at: time)
            switch settings.style {
            case .sweep: SweepStyle(lyrics: lyrics, lineIndex: idx, time: time)
            case .constellation: ConstellationStyle(lyrics: lyrics, lineIndex: idx, time: time)
            case .stacked: StackedStyle(lyrics: lyrics, lineIndex: idx, time: time,
                                        artworkURL: engine.track?.artworkURL)
            case .messages: MessagesStyle(lyrics: lyrics, lineIndex: idx, time: time)
            case .karaoke: KaraokeStyle(lyrics: lyrics, lineIndex: idx, time: time)
            case .kinetic: KineticStyle(lyrics: lyrics, lineIndex: idx, time: time)
            }
        } else {
            Color.clear.frame(width: 1, height: 1)
        }
    }
}

// MARK: - Karaoke: one clean line, words light left-to-right

struct KaraokeStyle: View {
    @EnvironmentObject var settings: Settings
    let lyrics: SyncedLyrics
    let lineIndex: Int?
    let time: Double

    var body: some View {
        Group {
            if let i = lineIndex, lyrics.lines.indices.contains(i),
               !lyrics.lines[i].words.isEmpty {
                let line = lyrics.lines[i]
                FlowWords(words: line.words, time: time,
                          size: 30 * settings.sizeScale, dim: 0.30)
                    .id(i)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 10)),
                        removal: .opacity.combined(with: .offset(y: -10))))
            } else {
                Color.clear.frame(height: 1)
            }
        }
        .animation(.easeOut(duration: 0.45), value: lineIndex)
        .shadow(color: .black.opacity(0.55), radius: 10, y: 1)
    }
}

// MARK: - Kinetic: large current line + faint upcoming line

struct KineticStyle: View {
    @EnvironmentObject var settings: Settings
    let lyrics: SyncedLyrics
    let lineIndex: Int?
    let time: Double

    var body: some View {
        VStack(spacing: 14) {
            if let i = lineIndex, lyrics.lines.indices.contains(i),
               !lyrics.lines[i].words.isEmpty {
                let line = lyrics.lines[i]
                FlowWords(words: line.words, time: time,
                          size: 44 * settings.sizeScale, dim: 0.22, weight: .bold)
                    .id("cur-\(i)")
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 16)).combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .offset(y: -16))))

                if let next = nextNonEmpty(after: i) {
                    Text(lyrics.lines[next].text)
                        .font(settings.resolvedFont(size: 24 * settings.sizeScale, weight: .medium))
                        .foregroundStyle(Color(hex: settings.textColorHex).opacity(0.28))
                        .multilineTextAlignment(.center)
                        .id("next-\(next)")
                        .transition(.opacity)
                }
            } else {
                Color.clear.frame(height: 1)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: lineIndex)
        .shadow(color: .black.opacity(0.6), radius: 14, y: 2)
    }

    private func nextNonEmpty(after i: Int) -> Int? {
        var j = i + 1
        while j < lyrics.lines.count {
            if !lyrics.lines[j].words.isEmpty { return j }
            j += 1
        }
        return nil
    }
}

// MARK: - Sweep: color fills across each word left→right as it's sung

struct SweepStyle: View {
    @EnvironmentObject var settings: Settings
    let lyrics: SyncedLyrics
    let lineIndex: Int?
    let time: Double

    var body: some View {
        VStack(spacing: 12) {
            if let i = lineIndex, lyrics.lines.indices.contains(i),
               !lyrics.lines[i].words.isEmpty {
                let line = lyrics.lines[i]
                SweepWords(words: line.words, time: time,
                           size: 40 * settings.sizeScale, weight: .semibold)
                    .id("sweep-\(i)")
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 12)),
                        removal: .opacity.combined(with: .offset(y: -12))))

                if let next = nextNonEmpty(after: i) {
                    Text(lyrics.lines[next].text)
                        .font(settings.resolvedFont(size: 22 * settings.sizeScale, weight: .regular))
                        .foregroundStyle(Color(hex: settings.textColorHex).opacity(0.26))
                        .multilineTextAlignment(.center)
                        .id("sweep-next-\(next)")
                        .transition(.opacity)
                }
            } else {
                Color.clear.frame(height: 1)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.88), value: lineIndex)
        .shadow(color: .black.opacity(0.6), radius: 12, y: 1)
    }

    private func nextNonEmpty(after i: Int) -> Int? {
        var j = i + 1
        while j < lyrics.lines.count {
            if !lyrics.lines[j].words.isEmpty { return j }
            j += 1
        }
        return nil
    }
}

/// A row of words where the sung portion is color-filled left→right.
struct SweepWords: View {
    @EnvironmentObject var settings: Settings
    let words: [LyricWord]
    let time: Double
    let size: CGFloat
    var weight: Font.Weight = .semibold

    var body: some View {
        FlowLayout(spacing: 0, lineSpacing: 6) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                SweepWord(
                    text: word.text + " ",
                    progress: fill(for: word),
                    font: settings.resolvedFont(size: size, weight: weight),
                    base: Color(hex: settings.textColorHex).opacity(0.30),
                    fill: Color(hex: settings.highlightColorHex)
                )
            }
        }
        .multilineTextAlignment(.center)
    }

    /// 0 = unsung (dim), 1 = fully sung (filled). Linear across the word's span.
    private func fill(for word: LyricWord) -> Double {
        let dur = max(0.08, word.end - word.start)
        return min(1, max(0, (time - word.start) / dur))
    }
}

/// One word drawn dim, with a bright copy revealed left→right by `progress`,
/// a short feathered edge giving the smooth karaoke wipe.
struct SweepWord: View {
    let text: String
    let progress: Double
    let font: Font
    let base: Color
    let fill: Color

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(base)
            .overlay(alignment: .leading) {
                Text(text)
                    .font(font)
                    .foregroundStyle(fill)
                    .mask(alignment: .leading) {
                        GeometryReader { g in
                            let w = g.size.width
                            let solid = max(0, w * progress - 7)
                            HStack(spacing: 0) {
                                Rectangle().fill(.black).frame(width: solid)
                                LinearGradient(colors: [.black, .clear],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 14)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .opacity(progress <= 0.001 ? 0 : 1)
            }
            .fixedSize()
    }
}

// MARK: - Constellation: words as a star-map, sung word brightens (reel hero)

/// Tiny deterministic RNG so each line's layout is stable frame-to-frame.
private struct Seeded {
    var s: UInt64
    init(seed: UInt64) { s = (seed &* 2654435761) | 1 }
    mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
    mutating func unit() -> Double { Double(next() % 100000) / 100000.0 }
}

struct ConstellationStyle: View {
    @EnvironmentObject var settings: Settings
    let lyrics: SyncedLyrics
    let lineIndex: Int?
    let time: Double

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let i = lineIndex, lyrics.lines.indices.contains(i),
                   !lyrics.lines[i].words.isEmpty {
                    let line = lyrics.lines[i]
                    // Lay the words on a real constellation when the count fits,
                    // otherwise a free scatter.
                    let shape = ConstellationCatalog.pick(wordCount: line.words.count, seed: i)
                    let pts = points(for: line.words.count, shape: shape, in: geo.size, seed: i)
                    let edges = shape?.edges.map { ($0.a, $0.b) } ?? sequentialEdges(line.words.count)
                    let active = activeIndex(line.words)   // last sung word, -1 if none
                    let hi = Color(hex: settings.highlightColorHex)
                    let tx = Color(hex: settings.textColorHex)

                    // Star lines + dots. A constellation line appears only once
                    // BOTH of its stars have been sung — it draws itself.
                    Canvas { ctx, _ in
                        for (a, b) in edges where a < pts.count && b < pts.count
                            && time >= line.words[a].start && time >= line.words[b].start {
                            var seg = Path()
                            seg.move(to: pts[a]); seg.addLine(to: pts[b])
                            ctx.stroke(seg, with: .color(hi.opacity(0.4)),
                                       style: StrokeStyle(lineWidth: 1, lineCap: .round))
                        }
                        for k in 0..<pts.count {
                            let sung = time >= line.words[k].start
                            guard sung || k <= active + 2 else { continue }
                            let isActive = (k == active)
                            let c = pts[k]
                            if sung {   // soft glow so the node reads as a star
                                let g: CGFloat = isActive ? 15 : 9
                                ctx.fill(Path(ellipseIn: CGRect(x: c.x - g, y: c.y - g, width: g * 2, height: g * 2)),
                                         with: .color(hi.opacity(isActive ? 0.30 : 0.16)))
                            }
                            let r: CGFloat = isActive ? 3.6 : (sung ? 2.4 : 1.6)
                            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                                     with: .color(sung ? hi.opacity(1) : tx.opacity(0.3)))
                        }
                    }

                    // Word labels sit just below their star.
                    ForEach(Array(line.words.enumerated()), id: \.offset) { k, w in
                        let sung = time >= w.start
                        let revealed = sung || k <= active + 2
                        if revealed {
                            let isActive = (k == active)
                            Text(w.text)
                                .font(settings.resolvedFont(
                                    size: (isActive ? 25 : 20) * settings.sizeScale,
                                    weight: isActive ? .bold : (sung ? .medium : .regular)))
                                .foregroundStyle(sung ? hi : tx)
                                .opacity(sung ? (isActive ? 1 : 0.85) : 0.3)  // upcoming = grey
                                .scaleEffect(isActive ? 1.08 : 1)
                                .shadow(color: .black.opacity(0.6), radius: 8, y: 1)
                                .position(x: pts[k].x, y: pts[k].y + 18)
                                .transition(.opacity)
                                .animation(.easeOut(duration: 0.3), value: revealed)
                                .animation(.easeOut(duration: 0.2), value: isActive)
                        }
                    }
                    .id(i)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: lineIndex)
        }
        .frame(height: 300 * min(settings.sizeScale, 1.4))
    }

    /// Index of the last word that has started, or -1 if none has yet.
    private func activeIndex(_ words: [LyricWord]) -> Int {
        var idx = -1
        for (k, w) in words.enumerated() where time >= w.start { idx = k }
        return idx
    }

    private func sequentialEdges(_ n: Int) -> [(Int, Int)] {
        guard n > 1 else { return [] }
        return (0..<(n - 1)).map { ($0, $0 + 1) }
    }

    /// Screen points for the words: a real constellation's stars (fitted, aspect
    /// mostly preserved) when available, else a left-to-right scatter.
    private func points(for count: Int, shape: Constellation?, in size: CGSize, seed: Int) -> [CGPoint] {
        if let c = shape {
            let availW = size.width * 0.72
            let availH = size.height * 0.92
            let base = min(availW, availH)
            let sx = min(availW, base * 1.4)   // mild horizontal spread, keep shape
            let sy = base
            let ox = (size.width - sx) / 2
            let oy = (size.height - sy) / 2
            return c.stars.map { CGPoint(x: ox + $0.x * sx, y: oy + $0.y * sy) }
        }
        // Fallback scatter for very short / very long lines.
        guard count > 0 else { return [] }
        var rng = Seeded(seed: UInt64(seed + 1))
        let insetX = size.width * 0.18, insetY = size.height * 0.30
        let w = max(1, size.width - insetX * 2), h = max(1, size.height - insetY * 2)
        return (0..<count).map { k in
            let fx = count == 1 ? 0.5 : Double(k) / Double(count - 1)
            let jx = (rng.unit() - 0.5) * 0.12
            let jy = (rng.unit() - 0.5) * 0.9
            return CGPoint(x: insetX + w * min(1, max(0, fx + jx)),
                           y: insetY + h * (0.5 + jy))
        }
    }
}

// MARK: - Stacked: big words stacked over blurred album art

struct StackedStyle: View {
    @EnvironmentObject var settings: Settings
    let lyrics: SyncedLyrics
    let lineIndex: Int?
    let time: Double
    let artworkURL: String?

    var body: some View {
        Group {
            if let i = lineIndex, lyrics.lines.indices.contains(i),
               !lyrics.lines[i].words.isEmpty {
                let words = lyrics.lines[i].words
                let size = fontSize(for: words.count)
                VStack(alignment: .leading, spacing: size * 0.06) {
                    ForEach(Array(words.enumerated()), id: \.offset) { _, w in
                        let sung = time >= w.start
                        Text(w.text)
                            .font(settings.resolvedFont(size: size, weight: .heavy))
                            .foregroundStyle(sung ? Color(hex: settings.highlightColorHex)
                                                  : Color(hex: settings.textColorHex).opacity(0.5))
                            .shadow(color: .black.opacity(0.7), radius: 8, y: 2)
                    }
                }
                .padding(.vertical, 22)
                .padding(.horizontal, 30)
                .background(cardBackground)   // art/gradient bounded to the card only
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.4), radius: 18, y: 6)
                .id(i)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)),
                                        removal: .opacity))
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: lineIndex)
    }

    private func fontSize(for count: Int) -> CGFloat {
        let base: CGFloat = 46
        let scaled = count > 5 ? base * 5 / CGFloat(count) : base
        return max(24, scaled) * settings.sizeScale
    }

    /// The album art (blurred + darkened) or a dark gradient, filling only the
    /// card behind the words — never the whole screen.
    @ViewBuilder private var cardBackground: some View {
        ZStack {
            darkGradient
            if let s = artworkURL, let url = URL(string: s) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                            .blur(radius: 26)
                            .overlay(Color.black.opacity(0.42))
                    } else {
                        Color.clear
                    }
                }
            }
        }
    }

    private var darkGradient: some View {
        LinearGradient(colors: [Color(white: 0.12), Color(white: 0.04)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Messages: lyric lines as alternating iMessage bubbles (Native Design)

struct MessagesStyle: View {
    @EnvironmentObject var settings: Settings
    let lyrics: SyncedLyrics
    let lineIndex: Int?
    let time: Double

    private let blue = Color(red: 0.04, green: 0.52, blue: 1.0)   // iMessage blue
    private let grey = Color(white: 0.24)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let cur = lineIndex {
                let shown = recentLines(upTo: cur)
                ForEach(shown, id: \.self) { i in
                    bubble(for: i, isCurrent: i == cur)
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .opacity))
                }
            }
        }
        .frame(maxWidth: 560, alignment: .leading)
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: lineIndex)
    }

    /// Up to the 4 most recent non-empty lines, oldest first.
    private func recentLines(upTo cur: Int) -> [Int] {
        var out: [Int] = []
        var i = cur
        while i >= 0 && out.count < 4 {
            if lyrics.lines.indices.contains(i), !lyrics.lines[i].words.isEmpty { out.append(i) }
            i -= 1
        }
        return out.reversed()
    }

    @ViewBuilder private func bubble(for i: Int, isCurrent: Bool) -> some View {
        let rightSide = (i % 2 == 1)
        HStack {
            if rightSide { Spacer(minLength: 40) }
            Text(lyrics.lines[i].text)
                .font(settings.resolvedFont(size: 19 * settings.sizeScale, weight: .medium))
                .foregroundStyle(.white)
                .padding(.vertical, 9).padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(rightSide ? blue : grey))
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                .opacity(isCurrent ? 1 : 0.55)
                .scaleEffect(isCurrent ? 1 : 0.98, anchor: rightSide ? .trailing : .leading)
            if !rightSide { Spacer(minLength: 40) }
        }
    }
}

// MARK: - Wrapping row of per-word views

struct FlowWords: View {
    @EnvironmentObject var settings: Settings
    let words: [LyricWord]
    let time: Double
    let size: CGFloat
    var dim: Double = 0.28
    var weight: Font.Weight = .semibold

    var body: some View {
        FlowLayout(spacing: 0, lineSpacing: 6) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                let l = look(for: word, at: time, dim: dim)
                Text(word.text + " ")
                    .font(settings.resolvedFont(size: size, weight: weight))
                    .foregroundStyle(color(for: word, l: l))
                    .opacity(l.opacity)
                    .scaleEffect(l.scale)
                    .offset(y: l.yOffset)
                    .blur(radius: l.blur)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func color(for word: LyricWord, l: WordLook) -> Color {
        // Fade from base text color to highlight as the word lights up.
        let p = smoothstep((time - (word.start - 0.08)) / 0.3)
        return blend(settings.textColorHex, settings.highlightColorHex, p)
    }
}

// MARK: - A simple center-justified flow layout for words

struct FlowLayout: Layout {
    var spacing: CGFloat = 0
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = layoutRows(maxWidth: maxWidth, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: min(width, maxWidth), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let rows = layoutRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for item in row.items {
                let s = subviews[item.index].sizeThatFits(.unspecified)
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + (row.height - s.height) / 2),
                    proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var items: [(index: Int, width: CGFloat)] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func layoutRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for (i, sub) in subviews.enumerated() {
            let s = sub.sizeThatFits(.unspecified)
            if !row.items.isEmpty && row.width + s.width > maxWidth {
                rows.append(row)
                row = Row()
            }
            row.items.append((i, s.width))
            row.width += s.width + (row.items.count > 1 ? spacing : 0)
            row.height = max(row.height, s.height)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
