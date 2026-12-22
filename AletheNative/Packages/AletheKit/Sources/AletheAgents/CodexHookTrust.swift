import CryptoKit
import Foundation

enum CodexHookTrust {
    private struct Handler: Encodable {
        var async = false
        var command: String
        var timeout: Int
        var type = "command"
    }

    private struct Identity: Encodable {
        enum CodingKeys: String, CodingKey {
            case event = "event_name", hooks, matcher
        }

        var event: String
        var hooks: [Handler]
        var matcher = ".*"
    }

    static func arguments(events: [String], command: String, timeout: Int) -> [String] {
        let states = events.compactMap { event -> String? in
            guard let hash = hash(event: event, command: command, timeout: timeout) else { return nil }
            let key = AgentHookWiring.toml("/<session-flags>/config.toml:\(event):0:0")
            return "\(key)={trusted_hash=\(AgentHookWiring.toml(hash))}"
        }
        return states.isEmpty ? [] : ["-c", "hooks.state={\(states.joined(separator: ","))}"]
    }

    static func hash(event: String, command: String, timeout: Int) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let identity = Identity(event: event, hooks: [Handler(command: command, timeout: timeout)])
        guard let data = try? encoder.encode(identity) else { return nil }
        return "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
