import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct UsageAccessProvidersTests {
    private let added = ["kimi", "opencode", "openrouter"]

    private func load(_ json: String?) async throws -> PreferencesDocument {
        let directory = FileManager.default.temporaryDirectory.appending(path: "alethe-usage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "preferences.json")
        if let json { try Data(json.utf8).write(to: url) }
        return try await DocumentStore<PreferencesDocument>(url: url).load().document
    }

    private func saved(_ extra: String = "") -> String {
        #"{"schemaVersion":2,"themeID":"nord","uiScale":1,"alwaysStartUnrestricted":false"# + extra + "}"
    }

    private func allowed(_ preferences: PreferencesDocument) -> [String] {
        added.filter(preferences.allowsUsageReading(of:))
    }

    @Test func aNewProfileKeepsKimiOpenCodeAndOpenRouterOff() async throws {
        var preferences = try await load(nil)
        preferences.keepUsageReadingFromBeforeConsent()
        #expect(allowed(preferences).isEmpty)
    }

    @Test func aProfileFromBeforeTheSwitchesKeepsThemOff() async throws {
        var preferences = try await load(saved())
        preferences.keepUsageReadingFromBeforeConsent()
        #expect(preferences.allowsUsageReading(of: "claude"), "what was already running stays on")
        #expect(allowed(preferences).isEmpty, "a provider added later never starts on")
    }

    @Test func aProfileSavedBeforeTheseProvidersKeepsThemOff() async throws {
        var preferences = try await load(saved(#","usageAccess":{"claude":true,"codex":true,"antigravity":true}"#))
        preferences.keepUsageReadingFromBeforeConsent()
        #expect(allowed(preferences).isEmpty)
    }

    @Test func turningOneOnSurvivesSavingAndLoadingUnderTheWindowsName() async throws {
        var preferences = try await load(saved())
        preferences.keepUsageReadingFromBeforeConsent()
        preferences.allowUsageReading(of: "openrouter")
        let encoded = try #require(String(bytes: JSONEncoder().encode(preferences), encoding: .utf8))
        #expect(encoded.contains(#""openrouter":true"#))
        var reloaded = try await load(encoded)
        reloaded.keepUsageReadingFromBeforeConsent()
        #expect(allowed(reloaded) == ["openrouter"])
        reloaded.stopUsageReading(of: "openrouter")
        #expect(allowed(reloaded).isEmpty)
    }
}
