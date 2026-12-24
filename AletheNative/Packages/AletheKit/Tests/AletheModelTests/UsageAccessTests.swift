import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct UsageAccessTests {
    private let providers = ToolbarItemKind.usageProviders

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
        providers.filter(preferences.allowsUsageReading(of:))
    }

    @Test func aNewProfileStartsWithEveryProviderOff() async throws {
        var preferences = try await load(nil)
        #expect(allowed(preferences).isEmpty)
        preferences.keepUsageReadingFromBeforeConsent()
        #expect(allowed(preferences).isEmpty)
    }

    @Test func anUnreadableFileStartsWithEveryProviderOff() async throws {
        var preferences = try await load("not json")
        preferences.keepUsageReadingFromBeforeConsent()
        #expect(allowed(preferences).isEmpty)
    }

    @Test func aFileFromBeforeTheConsentKeepsWhatWasAlreadyRunning() async throws {
        var everything = try await load(saved())
        #expect(allowed(everything).isEmpty, "nothing is allowed until the earlier choice is recorded")
        everything.keepUsageReadingFromBeforeConsent()
        #expect(allowed(everything) == providers)

        var partly = try await load(saved(#","toolbarItems":{"usage.claude":false}"#))
        partly.keepUsageReadingFromBeforeConsent()
        #expect(allowed(partly) == ["codex", "antigravity"], "a hidden indicator was not being read")
        partly.setToolbarItem(.usageClaude, shown: true)
        #expect(allowed(partly) == ["codex", "antigravity"], "showing the indicator does not allow the reading")
    }

    @Test func aSavedChoiceIsKeptAndAnUnnamedProviderStaysOff() async throws {
        var preferences = try await load(saved(#","usageAccess":{"claude":false,"codex":true}"#))
        preferences.keepUsageReadingFromBeforeConsent()
        #expect(allowed(preferences) == ["codex"])
    }

    @Test func turningOffSurvivesSavingAndLoadingAgain() async throws {
        var preferences = try await load(saved())
        preferences.keepUsageReadingFromBeforeConsent()
        preferences.stopUsageReading(of: "claude")
        let encoded = try #require(String(bytes: JSONEncoder().encode(preferences), encoding: .utf8))
        var reloaded = try await load(encoded)
        reloaded.keepUsageReadingFromBeforeConsent()
        #expect(allowed(reloaded) == ["codex", "antigravity"])
        reloaded.allowUsageReading(of: "claude")
        #expect(allowed(reloaded) == providers)
    }

    @Test func aNewProfileStaysOffAfterItIsSaved() async throws {
        let encoded = try #require(String(bytes: JSONEncoder().encode(PreferencesDocument()), encoding: .utf8))
        var reloaded = try await load(encoded)
        reloaded.keepUsageReadingFromBeforeConsent()
        #expect(allowed(reloaded).isEmpty)
    }
}
