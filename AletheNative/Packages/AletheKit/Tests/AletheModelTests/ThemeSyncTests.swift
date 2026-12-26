@testable import AletheModel
import Foundation
import Testing

@Suite struct ThemeSyncTests {
    private func decode(_ json: String) throws -> ThemeSync {
        try JSONDecoder().decode(ThemeSync.self, from: Data(json.utf8))
    }

    @Test func missingOrMalformedValuesFallBackToTheDefaults() throws {
        #expect(try decode("{}") == ThemeSync())
        let messy = try decode(#"{"followSystem":"yes","light":"  ","dark":"nord"}"#)
        #expect(messy == ThemeSync(followSystem: false, light: ThemeSync.defaultLight, dark: "nord"))
    }

    @Test func thePickedThemeMatchesTheSystemMode() {
        let sync = ThemeSync(followSystem: true, light: "min-light", dark: "dracula")
        #expect(sync.theme(systemIsDark: true) == "dracula")
        #expect(sync.theme(systemIsDark: false) == "min-light")
    }

    @Test func turningItOnKeepsTheThemeInUseUnderItsMode() {
        let dark = ThemeSync().following(from: "nord", isLight: false)
        #expect(dark == ThemeSync(followSystem: true, light: ThemeSync.defaultLight, dark: "nord"))
        #expect(ThemeSync().following(from: "min-light", isLight: true).light == "min-light")
    }

    @Test func themeSyncRoundTripsInPreferencesUnderTheWindowsKeys() throws {
        var preferences = PreferencesDocument()
        let empty = try JSONSerialization.jsonObject(with: JSONEncoder().encode(preferences)) as? [String: Any]
        #expect(empty?["themeSync"] == nil)
        preferences.themeSync = ThemeSync(followSystem: true, light: "min-light", dark: "dracula")
        let data = try JSONEncoder().encode(preferences)
        let raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let stored = try #require(raw["themeSync"] as? [String: Any])
        #expect(stored["followSystem"] as? Bool == true)
        #expect(stored["light"] as? String == "min-light")
        #expect(stored["dark"] as? String == "dracula")
        #expect(try JSONDecoder().decode(PreferencesDocument.self, from: data) == preferences)
    }
}
