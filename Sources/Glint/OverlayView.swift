import SwiftUI
import GlintCore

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
            // Steady frame cadence while showing; fully paused when idle so an
            // empty overlay costs no CPU.
            TimelineView(.animation(minimumInterval: nil, paused: !engine.shouldShow)) { _ in
                content
                    .frame(width: geo.size.width, height: geo.size.height,
                           alignment: alignment)
                    .padding(.horizontal, 64)
                    .padding(.vertical, 90)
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
