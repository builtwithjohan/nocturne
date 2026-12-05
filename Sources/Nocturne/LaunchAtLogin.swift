import Foundation
import ServiceManagement

/// Registers Nocturne as a login item via the modern ServiceManagement API
/// (macOS 13+). No helper bundle required.
enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func set(_ on: Bool) {
        do {
            if on {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            NSLog("Nocturne: launch-at-login toggle failed: \(error.localizedDescription)")
        }
    }
}
