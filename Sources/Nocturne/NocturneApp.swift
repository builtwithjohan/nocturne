import SwiftUI
import AppKit
import Combine

@main
struct NocturneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var engine = LyricsEngine.shared
    @StateObject private var settings = Settings.shared

    var body: some Scene {
        MenuBarExtra("Nocturne", systemImage: "music.note.list") {
            MenuContent()
                .environmentObject(engine)
                .environmentObject(settings)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayController?
    private var bag = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Offscreen style render for verification:  Nocturne --render <style> <out.png>
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--render"), args.count > i + 2 {
            RenderHarness.run(styleID: args[i + 1], outPath: args[i + 2])
            return // RenderHarness calls exit()
        }
        if let i = args.firstIndex(of: "--render-menu"), args.count > i + 1 {
            RenderHarness.runMenu(outPath: args[i + 1])
            return
        }

        // Menu-bar only: no Dock icon, never a foreground app.
        NSApp.setActivationPolicy(.accessory)

        let engine = LyricsEngine.shared
        let settings = Settings.shared
        engine.start()

        let overlay = OverlayController(engine: engine, settings: settings)
        self.overlay = overlay
        if settings.enabled { overlay.show() }

        settings.$enabled
            .removeDuplicates()
            .sink { [weak overlay] on in
                if on { overlay?.show() } else { overlay?.hide() }
            }
            .store(in: &bag)
    }
}
