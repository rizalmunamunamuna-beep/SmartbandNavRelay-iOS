import Foundation

final class PrefsManager {
    private let defaults: UserDefaults
    private let storageKey = "com.example.navrelay.settings.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadSettings() -> RelaySettings {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(RelaySettings.self, from: data) else {
            return RelaySettings()
        }
        return decoded
    }

    func saveSettings(_ settings: RelaySettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: storageKey)
    }

    func resetToDefaults() {
        defaults.removeObject(forKey: storageKey)
    }
}
