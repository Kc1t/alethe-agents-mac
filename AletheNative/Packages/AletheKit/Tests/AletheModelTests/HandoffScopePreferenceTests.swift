@testable import AletheModel
import Foundation
import Testing

@Suite struct HandoffScopePreferenceTests {
    @Test func theScopeSurvivesARoundTrip() throws {
        var preferences = PreferencesDocument.initial
        preferences.handoffScope = "user-only"
        let decoded = try JSONDecoder().decode(PreferencesDocument.self, from: JSONEncoder().encode(preferences))
        #expect(decoded.handoffScope == "user-only")
    }

    @Test func aFileWithoutTheScopeLeavesItUnset() throws {
        let json = #"{"schemaVersion":2,"themeID":"elite-indigo","uiScale":1,"alwaysStartUnrestricted":false}"#
        let preferences = try JSONDecoder().decode(PreferencesDocument.self, from: Data(json.utf8))
        #expect(preferences.handoffScope == nil)
        let written = try JSONEncoder().encode(preferences)
        let object = try JSONSerialization.jsonObject(with: written) as? [String: Any]
        #expect(object?["handoffScope"] == nil)
    }
}
