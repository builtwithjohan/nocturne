import SwiftUI
import AppKit
import NocturneCore

/// Offscreen renderer for verifying style appearance without capturing the
/// screen. Invoked with:  Nocturne --render <style> <out.png>
/// It draws the demo lyrics at three moments so word-by-word lighting is visible.
@MainActor
enum RenderHarness {
    static let demo: SyncedLyrics = LRCParser.parse("""
    [00:00.00]<00:00.00>Watch <00:00.45>the <00:00.80>words <00:01.25>light <00:01.75>up
    [00:02.40]<00:02.40>one <00:02.80>word <00:03.20>at <00:03.50>a <00:03.80>time
    [00:04.60]<00:04.60>synced <00:05.10>to <00:05.40>the <00:05.80>moment
    [00:07.00]<00:07.00>each <00:07.40>word <00:07.80>is <00:08.10>sung
    """)

    static func runMenu(outPath: String) {
        let view = MenuContent()
            .environmentObject(LyricsEngine.shared)
            .environmentObject(Settings.shared)
            .background(Color(white: 0.14))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let img = renderer.nsImage,
              let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("menu render failed\n".utf8)); exit(2)
        }
        do { try png.write(to: URL(fileURLWithPath: outPath)); print("wrote \(outPath)"); exit(0) }
        catch { FileHandle.standardError.write(Data("write failed: \(error)\n".utf8)); exit(3) }
    }

    static func run(styleID: String, outPath: String) {
        let style = NocturneStyle(rawValue: styleID) ?? .kinetic
        let settings = Settings.shared

        // Three moments spread across lines to show progression (and, for the
        // Messages style, the thread building up).
        let times: [Double] = [1.6, 5.0, 8.0]
        let frame = CGSize(width: 1000, height: 300)

        let strip = VStack(spacing: 0) {
            ForEach(Array(times.enumerated()), id: \.offset) { _, t in
                ZStack {
                    LinearGradient(colors: [Color(white: 0.09), Color(white: 0.04)],
                                   startPoint: .top, endPoint: .bottom)
                    frameView(style: style, time: t)
                        .environmentObject(settings)
                        .frame(width: frame.width, height: frame.height, alignment: .center)
                }
                .frame(width: frame.width, height: frame.height)
            }
        }
        .frame(width: frame.width, height: frame.height * CGFloat(times.count))

        let renderer = ImageRenderer(content: strip)
        renderer.scale = 2
        guard let img = renderer.nsImage,
              let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("render failed\n".utf8))
            exit(2)
        }
        do {
            try png.write(to: URL(fileURLWithPath: outPath))
            print("wrote \(outPath)")
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("write failed: \(error)\n".utf8))
            exit(3)
        }
    }

    @ViewBuilder
    static func frameView(style: NocturneStyle, time: Double) -> some View {
        switch style {
        case .sweep:
            SweepStyle(lyrics: demo, lineIndex: demo.lineIndex(at: time), time: time)
        case .constellation:
            ConstellationStyle(lyrics: demo, lineIndex: demo.lineIndex(at: time), time: time)
        case .stacked:
            StackedStyle(lyrics: demo, lineIndex: demo.lineIndex(at: time), time: time, artworkURL: nil)
        case .messages:
            MessagesStyle(lyrics: demo, lineIndex: demo.lineIndex(at: time), time: time)
        case .karaoke:
            KaraokeStyle(lyrics: demo, lineIndex: demo.lineIndex(at: time), time: time)
        case .kinetic:
            KineticStyle(lyrics: demo, lineIndex: demo.lineIndex(at: time), time: time)
        }
    }
}
