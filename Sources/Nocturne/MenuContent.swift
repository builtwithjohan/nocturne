import SwiftUI
import AppKit

struct MenuContent: View {
    @EnvironmentObject var engine: LyricsEngine
    @EnvironmentObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Divider()
            statusSection
            Divider()
            styleSection
            appearanceSection
            Divider()
            timingSection
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Image(systemName: "music.note")
            Text("Nocturne").font(.headline)
            Spacer()
            Toggle("", isOn: $settings.enabled).labelsHidden().toggleStyle(.switch)
        }
    }

    // MARK: Status checklist

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let t = engine.track {
                Text("\(t.title) — \(t.artist)")
                    .font(.subheadline).lineLimit(1).truncationMode(.tail)
            }
            check("Music app open", engine.status.playerRunning,
                  detail: engine.status.source)
            if engine.status.playerRunning && !engine.status.permissionOK {
                check("Permission to read player", false,
                      detail: "Grant in Automation settings")
            }
            check("Track detected", engine.status.trackSeen)
            if engine.status.fetching {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Finding lyrics…").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                check("Lyrics found", engine.status.lyricsFound)
                if engine.status.lyricsFound {
                    Text(engine.status.realTiming ? "Word-level timing" : "Line timing (words estimated)")
                        .font(.caption2).foregroundStyle(.secondary)
                        .padding(.leading, 20)
                }
            }
            if engine.status.playerRunning && !engine.status.permissionOK {
                Button("Open Automation Settings") { openAutomationSettings() }
                    .controlSize(.small).padding(.top, 2)
            }
        }
    }

    private func check(_ label: String, _ ok: Bool, detail: String? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ok ? Color.green : Color.secondary)
            Text(label)
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            Spacer()
        }
        .font(.callout)
    }

    // MARK: Style

    private var styleSection: some View {
        HStack {
            Text("Style").font(.callout)
            Picker("", selection: $settings.styleID) {
                ForEach(NocturneStyle.allCases) { s in Text(s.label).tag(s.rawValue) }
            }
            .labelsHidden()                       // dropdown (menu) — fits 6 styles
            Spacer(minLength: 8)
            Toggle("Preview", isOn: $engine.demoMode)
                .toggleStyle(.button).controlSize(.small).font(.caption)
        }
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Font").font(.callout)
                Spacer()
                Picker("", selection: $settings.fontName) {
                    ForEach(Settings.fonts, id: \.name) { f in Text(f.display).tag(f.name) }
                }.labelsHidden().frame(width: 150)
            }
            HStack {
                Text("Size").font(.callout)
                Slider(value: $settings.sizeScale, in: 0.6...1.8)
                Text("\(Int(settings.sizeScale * 100))%")
                    .font(.caption).monospacedDigit().frame(width: 40, alignment: .trailing)
            }
            HStack {
                Text("Position").font(.callout)
                Picker("", selection: $settings.anchorID) {
                    ForEach(OverlayAnchor.allCases) { a in Text(a.label).tag(a.rawValue) }
                }.labelsHidden()
                Spacer()
            }
            HStack(spacing: 14) {
                ColorPicker("Text", selection: hexBinding(\.textColorHex), supportsOpacity: false)
                    .fixedSize()
                ColorPicker("Highlight", selection: hexBinding(\.highlightColorHex), supportsOpacity: false)
                    .fixedSize()
                Spacer()
                Button("Reset") { settings.resetColors() }.controlSize(.small)
            }
            .font(.callout)
            Toggle("Show while paused", isOn: $settings.showWhenPaused).font(.callout)
            VStack(alignment: .leading, spacing: 1) {
                Toggle("Show on lock screen", isOn: $settings.showOnLockScreen).font(.callout)
                Text("Experimental · hidden while entering your password")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Timing nudge

    private var timingSection: some View {
        HStack {
            Text("Timing").font(.callout)
            Spacer()
            Button { settings.nudge -= 0.25 } label: { Image(systemName: "minus") }
            Text(String(format: "%+.2fs", settings.nudge))
                .font(.caption).monospacedDigit().frame(width: 56)
            Button { settings.nudge += 0.25 } label: { Image(systemName: "plus") }
            Button("Reset") { settings.nudge = 0 }.controlSize(.small)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Text("LRCLIB · open source").font(.caption2).foregroundStyle(.secondary)
            Spacer()
            Button("Quit Nocturne") { NSApp.terminate(nil) }
        }
    }

    // MARK: Helpers

    private func hexBinding(_ key: ReferenceWritableKeyPath<Settings, String>) -> Binding<Color> {
        Binding(
            get: { Color(hex: settings[keyPath: key]) },
            set: { settings[keyPath: key] = NSColor($0).hexString }
        )
    }

    private func openAutomationSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!
        NSWorkspace.shared.open(url)
    }
}
