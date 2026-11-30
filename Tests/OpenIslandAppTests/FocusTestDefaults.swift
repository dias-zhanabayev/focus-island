import Foundation
import FocusCore

extension UserDefaults {
    static func focusTest(_ prefix: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "\(prefix)-\(UUID().uuidString)")!
        var settings = FocusSettings()
        settings.nextActionEnabled = true
        settings.nextActionDelay = 15
        settings.distractionThreshold = 20
        settings.save(to: defaults)
        return defaults
    }
}
