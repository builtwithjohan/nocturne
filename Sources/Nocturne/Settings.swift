import SwiftUI

enum NocturneStyle: String, CaseIterable, Identifiable {
    case sweep         // color fills across each word left→right as it's sung
    case constellation // words scattered as a star-map, sung word brightens (reel hero)
    case stacked       // big words stacked over blurred album art
    case messages      // lyric lines as alternating iMessage bubbles (Native Design)
    case kinetic       // current line large & centered, words blur-fade in
    case karaoke       // one slim clean line, each word lights as it is sung

    var id: String { rawValue }
    var label: String {
        switch self {
        case .sweep: return "Sweep"
        case .constellation: return "Constellation"
        case .stacked: return "Stacked"
        case .messages: return "Messages"
        case .kinetic: return "Kinetic"
        case .karaoke: return "Karaoke"
        }
    }
}

enum OverlayAnchor: String, CaseIterable, Identifiable {
    case bottom, center, top
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

/// User-facing settings, persisted in UserDefaults. @MainActor because the
/// overlay and menu bind to it directly.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()

    private let d = UserDefaults.standard

    @Published var enabled: Bool { didSet { d.set(enabled, forKey: "enabled") } }
    @Published var styleID: String { didSet { d.set(styleID, forKey: "styleID") } }
    @Published var fontName: String { didSet { d.set(fontName, forKey: "fontName") } }
    @Published var sizeScale: Double { didSet { d.set(sizeScale, forKey: "sizeScale") } }
    @Published var textColorHex: String { didSet { d.set(textColorHex, forKey: "textColorHex") } }
    @Published var highlightColorHex: String { didSet { d.set(highlightColorHex, forKey: "highlightColorHex") } }
    @Published var nudge: Double { didSet { d.set(nudge, forKey: "nudge") } }
    @Published var anchorID: String { didSet { d.set(anchorID, forKey: "anchorID") } }
    @Published var showWhenPaused: Bool { didSet { d.set(showWhenPaused, forKey: "showWhenPaused") } }
    @Published var showOnLockScreen: Bool { didSet { d.set(showOnLockScreen, forKey: "showOnLockScreen") } }

    var style: NocturneStyle { NocturneStyle(rawValue: styleID) ?? .karaoke }
    var anchor: OverlayAnchor { OverlayAnchor(rawValue: anchorID) ?? .bottom }

    /// Fonts offered in the menu (SF Pro + a few elegant system faces).
    static let fonts: [(name: String, display: String)] = [
        ("SF Pro Rounded", "SF Rounded"),
        (".AppleSystemUIFont", "SF Pro"),
        ("New York", "New York"),
        ("Helvetica Neue", "Helvetica Neue"),
        ("Avenir Next", "Avenir Next"),
        ("Futura", "Futura"),
        ("Didot", "Didot"),
    ]

    private init() {
        enabled = (d.object(forKey: "enabled") as? Bool) ?? true
        styleID = (d.string(forKey: "styleID")) ?? NocturneStyle.constellation.rawValue
        fontName = (d.string(forKey: "fontName")) ?? "SF Pro Rounded"
        sizeScale = (d.object(forKey: "sizeScale") as? Double) ?? 1.0
        textColorHex = (d.string(forKey: "textColorHex")) ?? "#FFFFFF"
        highlightColorHex = (d.string(forKey: "highlightColorHex")) ?? "#FFFFFF"
        nudge = (d.object(forKey: "nudge") as? Double) ?? 0.0
        anchorID = (d.string(forKey: "anchorID")) ?? OverlayAnchor.bottom.rawValue
        showWhenPaused = (d.object(forKey: "showWhenPaused") as? Bool) ?? true
        showOnLockScreen = (d.object(forKey: "showOnLockScreen") as? Bool) ?? true
    }

    func resetColors() {
        textColorHex = "#FFFFFF"
        highlightColorHex = "#FFFFFF"
    }

    func resetSize() { sizeScale = 1.0 }

    func resolvedFont(size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        if fontName == ".AppleSystemUIFont" {
            return .system(size: size, weight: weight, design: .default)
        }
        if fontName == "SF Pro Rounded" {
            return .system(size: size, weight: weight, design: .rounded)
        }
        if fontName == "New York" {
            return .system(size: size, weight: weight, design: .serif)
        }
        return .custom(fontName, size: size)
    }
}

// MARK: - Hex color helpers

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r, g, b: Double
        if s.count == 6 {
            r = Double((v & 0xFF0000) >> 16) / 255
            g = Double((v & 0x00FF00) >> 8) / 255
            b = Double(v & 0x0000FF) / 255
        } else {
            r = 1; g = 1; b = 1
        }
        self = Color(red: r, green: g, blue: b)
    }
}

extension NSColor {
    var hexString: String {
        guard let rgb = usingColorSpace(.sRGB) else { return "#FFFFFF" }
        let r = Int((rgb.redComponent * 255).rounded())
        let g = Int((rgb.greenComponent * 255).rounded())
        let b = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
