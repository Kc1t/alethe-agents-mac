import AletheFoundation
@testable import AletheModel
import Foundation
import Testing

@Suite struct NewInstallDefaultsTests {
    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "alethe-\(UUID().uuidString)")
    }

    @Test func aNewInstallTakesTheWindowsLook() {
        let fresh = PreferencesDocument.newInstall
        #expect(fresh.themeID == "elite-pure-black")
        #expect(fresh.visualStyle == "clean")
        #expect(fresh.reducedMotion == true)
        #expect(fresh.uiScale == 0.9)
    }

    @MainActor @Test func aFreshFileStartsWithTheNewLook() async {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = await PreferencesModel.loadStartingNew(from: root.appending(path: "preferences.json"),
                                                          dataRootOverride: nil)
        #expect(model.document == PreferencesDocument.newInstall)
    }

    @MainActor @Test func anExistingProfileKeepsItsLook() async throws {
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "preferences.json")
        let version = PreferencesDocument.currentVersion
        let saved = #"{"schemaVersion":\#(version),"themeID":"elite-indigo","uiScale":1,"#
            + #""alwaysStartUnrestricted":false}"#
        try Data(saved.utf8).write(to: url)
        let model = await PreferencesModel.loadStartingNew(from: url, dataRootOverride: nil)
        #expect(model.document.themeID == "elite-indigo")
        #expect(model.document.uiScale == 1)
        #expect(model.document.visualStyle == nil)
        #expect(model.document.reducedMotion == nil)
    }

    @Test func onlyAFreshFileOutsideTestsGetsTheNewLook() {
        #expect(NewInstallLook.applies(to: .fresh, dataRootOverride: nil))
        #expect(!NewInstallLook.applies(to: .fresh, dataRootOverride: "/tmp/alethe-test"))
        #expect(!NewInstallLook.applies(to: .loaded, dataRootOverride: nil))
        #expect(!NewInstallLook.applies(to: .recoveredFromCorruption(movedTo: URL(filePath: "/tmp/x")),
                                        dataRootOverride: nil))
    }
}
