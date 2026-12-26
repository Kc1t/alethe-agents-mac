@testable import AletheIntegrations
import Foundation
import Testing

@Suite struct McpRegistryReviewTests {
    private func entry(repository: String?) -> McpCatalogEntry {
        McpCatalogEntry(id: "io.github.acme/files", suggestedName: "files", title: "Acme Files", description: "",
                        version: "1.4.0", repositoryUrl: repository, installs: [])
    }

    @Test func theReviewShowsWhereTheServerComesFrom() {
        let review = McpRegistryReview(entry: entry(repository: "https://github.com/acme/files"))
        #expect(review.origin == "io.github.acme/files")
        #expect(review.title == "Acme Files")
        #expect(review.version == "1.4.0")
        #expect(review.repository?.absoluteString == "https://github.com/acme/files")
    }

    @Test func savingWaitsForTheAcknowledgement() {
        var review = McpRegistryReview(entry: entry(repository: nil))
        #expect(!review.allowsSaving)
        review.acknowledged = true
        #expect(review.allowsSaving)
    }

    @Test func onlyWebAddressesCanBeOpened() {
        #expect(McpRegistryReview(entry: entry(repository: "javascript:alert(1)")).repository == nil)
        #expect(McpRegistryReview(entry: entry(repository: "file:///etc/hosts")).repository == nil)
        #expect(McpRegistryReview(entry: entry(repository: "mailto:someone@example.com")).repository == nil)
        #expect(McpRegistryReview(entry: entry(repository: "http://")).repository == nil)
        #expect(McpRegistryReview(entry: entry(repository: " HTTP://example.com/x ")).repository != nil)
        #expect(McpRegistryReview(entry: entry(repository: "github.com/acme/files")).repository?.absoluteString
            == "https://github.com/acme/files")
    }
}
