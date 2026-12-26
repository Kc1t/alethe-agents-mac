import AletheIntegrations
@testable import AletheOrchestrator
import Foundation
import Testing

private func scratch() -> PlaybooksFile {
    let folder = FileManager.default.temporaryDirectory.appending(path: "alethe-playbooks-\(UUID().uuidString)")
    return PlaybooksFile(url: folder.appending(path: PlaybooksFile.fileName))
}

private func failure(_ write: () throws(PlaybooksFileError) -> Void) -> String {
    do throws(PlaybooksFileError) {
        try write()
        return ""
    } catch {
        return error.message
    }
}

@Suite struct PlaybooksFileTests {
    @Test func theFileSitsBesideTheSkillPolicyUnderTheWindowsName() {
        let path = { (environment: [String: String]) in
            PlaybooksFile.standard(environment: environment, home: URL(filePath: "/Users/me")).url.path
        }
        #expect(path([:]) == "/Users/me/.config/alethe/alethe-playbooks.yaml")
        #expect(path(["XDG_CONFIG_HOME": "/cfg"]) == "/cfg/alethe/alethe-playbooks.yaml")
        #expect(path(["ALETHE_ORCHESTRATE_POLICY": "/p/policy.json"]) == "/p/alethe-playbooks.yaml")
        #expect(path(["ALETHE_ORCHESTRATE_PLAYBOOKS": "/x/mine.yaml"]) == "/x/mine.yaml")
    }

    @Test func theBundledPlaybooksStandInUntilThePersonSavesACopy() throws {
        let file = scratch()
        let read = try file.read()
        #expect(!read.custom)
        #expect(read.text == PlaybooksFile.bundled)
        #expect(read.path == file.url.path)

        let saved = try file.write("version: 1\nplaybooks: {}\n")
        #expect(saved.custom)
        #expect(saved.text == "version: 1\nplaybooks: {}\n")
        let again = try file.write("version: 1\nplaybooks: { a: {} }\n")
        #expect(again.text == "version: 1\nplaybooks: { a: {} }\n")
        #expect(!FileManager.default.fileExists(atPath: file.url.deletingPathExtension().path + ".yaml.tmp"))
    }

    @Test func resettingPlaybooksKeepsTheBrokenCopyAside() throws {
        let file = scratch()
        try file.write("playbooks: [unclosed\n")
        let reset = try file.reset()
        #expect(reset.text == PlaybooksFile.bundled)
        #expect(reset.custom)
        #expect(file.backup.lastPathComponent == "alethe-playbooks.yaml.bak")
        #expect(try String(contentsOf: file.backup, encoding: .utf8) == "playbooks: [unclosed\n")
    }

    @Test func emptyOrOversizedPlaybooksAreRefused() {
        let file = scratch()
        let empty = failure { () throws(PlaybooksFileError) in _ = try file.write("  \n") }
        #expect(empty == "invalid_playbooks")
        let oversized = String(repeating: "a", count: PlaybooksFile.maxBytes + 1)
        let large = failure { () throws(PlaybooksFileError) in _ = try file.write(oversized) }
        #expect(large == "invalid_playbooks")
    }

    @Test func aWindowsFileRoundTripsThroughTheEditorsWriter() throws {
        let file = scratch()
        try file.write(PlaybooksFile.bundled)
        let windows = try PlaybooksYAML.parse(try file.read().text)
        try file.write(PlaybooksYAML.emit(windows))
        let written = try file.read().text
        #expect(try PlaybooksYAML.parse(written) == windows)
        let profiles = try #require(try PlaybooksYAML.parse(written).objectValue?["profiles"]?.objectValue)
        #expect(profiles.keys == ["base", "savings", "aggressive"])
        let quota = try PlaybooksYAML.parse(written).objectValue?["quota"]?.objectValue
        #expect(quota?["planEnds"]?.objectValue?.isEmpty == true)
        #expect(quota?["spareWithinHours"] == 24)
    }
}
