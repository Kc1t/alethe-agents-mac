@testable import AletheAgents
import Foundation
import Testing

@Suite struct HandoffPacketTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "alethe-handoff-packets-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func permissions(of url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return attributes[.posixPermissions] as? Int ?? -1
    }

    @Test func onlyTheOwnerCanReadThePacket() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try Handoff.materialize("# capsule", in: root)
        #expect(try permissions(of: file) == 0o600)
        #expect(try permissions(of: file.deletingLastPathComponent()) == 0o700)
    }

    @Test func aSecretPastedWhileEditingIsHiddenAgain() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let edited = "# capsule\n\nUse OPENAI_API_KEY=sk-proj-abcdefghijklmnop for the call.\n"
        let file = try Handoff.materialize(edited, in: root)
        let written = try String(contentsOf: file, encoding: .utf8)
        #expect(!written.contains("sk-proj-abcdefghijklmnop"))
        #expect(written.contains("[REDACTED]"))
    }
}
