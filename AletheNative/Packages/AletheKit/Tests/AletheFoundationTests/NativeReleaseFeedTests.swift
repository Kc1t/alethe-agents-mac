@testable import AletheFoundation
import Foundation
import Testing

@Suite struct NativeReleaseFeedTests {
    private static let dmg = "Alethe-macOS-universal.dmg"

    private func entry(_ tag: String, repository: String = NativeReleaseFeed.repository, draft: Bool = false,
                       prerelease: Bool = false, assets: [String] = [dmg, dmg + ".sha256"]) -> [String: Any] {
        let root = "https://github.com/\(repository)/releases"
        return ["tag_name": tag, "html_url": "\(root)/tag/\(tag)", "draft": draft, "prerelease": prerelease,
                "body": "notes of \(tag)", "published_at": "2026-12-14T17:06:02Z",
                "assets": assets.map { ["name": $0, "browser_download_url": "\(root)/download/\(tag)/\($0)"] }]
    }

    private func releases(_ entries: [String: Any]...) throws -> [NativeRelease] {
        try NativeReleaseFeed.releases(in: JSONSerialization.data(withJSONObject: entries))
    }

    @Test func asksTheMacRepository() {
        #expect(NativeReleaseFeed.repository == "Kc1t/alethe-agents-mac")
        #expect(NativeReleaseFeed.endpoint
                == "https://api.github.com/repos/Kc1t/alethe-agents-mac/releases?per_page=20")
    }

    @Test func readsThePublishedReleaseAndItsInstaller() throws {
        let release = try #require(try releases(entry("v0.1.0", assets: [Self.dmg + ".sha256", Self.dmg])).first)
        #expect(release.tag == "v0.1.0")
        #expect(release.version.text == "0.1.0")
        #expect(release.page.absoluteString == "https://github.com/Kc1t/alethe-agents-mac/releases/tag/v0.1.0")
        #expect(release.installer.absoluteString
                == "https://github.com/Kc1t/alethe-agents-mac/releases/download/v0.1.0/Alethe-macOS-universal.dmg")
        #expect(release.notes == "notes of v0.1.0")
        #expect(release.published == Date(timeIntervalSince1970: 1_797_267_962))
    }

    @Test func listsOnlyOlderVersionsNewestFirst() throws {
        let published = try releases(entry("v0.9.0"), entry("v0.10.0"), entry("v0.1.0"), entry("v0.11.0"))
        #expect(NativeReleaseFeed.older(than: "0.10.0", in: published).map(\.tag) == ["v0.9.0", "v0.1.0"])
        #expect(NativeReleaseFeed.older(than: "0.1.0", in: published).isEmpty)
        #expect(NativeReleaseFeed.older(than: "not-a-version", in: published).isEmpty)
    }

    @Test func offersOnlyVersionsNewerThanTheInstalledOne() throws {
        let published = try releases(entry("v0.9.0"), entry("v0.10.0"), entry("v0.1.0"))
        #expect(published.map(\.tag) == ["v0.10.0", "v0.9.0", "v0.1.0"])
        #expect(NativeReleaseFeed.update(from: "0.1.0", in: published)?.tag == "v0.10.0")
        #expect(NativeReleaseFeed.update(from: "0.10.0", in: published) == nil)
        #expect(NativeReleaseFeed.update(from: "1.0.0", in: published) == nil)
        #expect(NativeReleaseFeed.update(from: "unknown", in: published) == nil)
    }

    @Test func skipsReleasesThatAreNotStableMacInstallers() throws {
        let published = try releases(
            entry("v0.2.0", draft: true), entry("v0.3.0", prerelease: true), entry("v0.4.0", assets: []),
            entry("v0.5.0", assets: ["Alethe_setup.exe", Self.dmg + ".sha256"]), entry("mac-native-v2-preview.1"),
            entry("v0.6")
        )
        #expect(published.isEmpty)
    }

    @Test func acceptsReleasesAfterTheMoveToTheOrganization() throws {
        let published = try releases(entry("v0.2.1"), entry("v0.3.0", repository: "aletheagents/alethe-agents-mac"))
        let update = try #require(NativeReleaseFeed.update(from: "0.2.1", in: published))
        #expect(update.tag == "v0.3.0")
        #expect(update.installer.absoluteString
                == "https://github.com/aletheagents/alethe-agents-mac/releases/download/v0.3.0/Alethe-macOS-universal.dmg")
    }

    @Test func refusesReleasesOfOtherRepositories() throws {
        #expect(try releases(entry("v1.7.10", repository: "Kc1t/alethe-agents"),
                             entry("v9.0.0", repository: "HayatoG/alethe-agents"),
                             entry("v9.0.1", repository: "Kc1t/alethe-agents-mac-copy"),
                             entry("v9.0.3", repository: "aletheagents/alethe-agents"),
                             entry("v9.0.4", repository: "aletheagents/alethe-agents-mac-copy")).isEmpty)
        var mixed = entry("v9.0.2")
        mixed["assets"] = [["name": Self.dmg, "browser_download_url": "https://example.com/\(Self.dmg)"]]
        #expect(try releases(mixed).isEmpty)
    }

    @Test func versionsCompareNumericallyAndRejectOtherTags() throws {
        let old = try #require(NativeVersion("0.9.12")), new = try #require(NativeVersion("mac-native-v0.10.1"))
        #expect(old < new)
        #expect(["", "v1", "v1.2", "v1.2.3.4", "v1..3", "1.2.x", "v1.2.3-beta"].allSatisfy { NativeVersion($0) == nil })
    }
}
