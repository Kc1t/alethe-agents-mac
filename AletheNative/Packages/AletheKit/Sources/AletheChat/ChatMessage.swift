import AletheFoundation
import Foundation

public enum ChatMessage: Hashable, Sendable, Identifiable {
    case user(ChatUserMessage)
    case assistant(ChatAssistantMessage)
    case unknown(JSONObject)

    public var id: String {
        if case .user(let message) = self { return message.id }
        if case .assistant(let message) = self { return message.id }
        guard case .unknown(let fields) = self else { return "" }
        return fields["id"]?.stringValue ?? ""
    }

    public var role: String {
        if case .user = self { return "user" }
        if case .assistant = self { return "assistant" }
        guard case .unknown(let fields) = self else { return "" }
        return fields["role"]?.stringValue ?? ""
    }
}

extension ChatMessage: Codable {
    private enum CodingKeys: String, CodingKey { case role }

    public init(from decoder: Decoder) throws {
        let role = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(String.self, forKey: .role)
        if role == "user", let message = try? ChatUserMessage(from: decoder) {
            self = .user(message)
        } else if role == "assistant", let message = try? ChatAssistantMessage(from: decoder) {
            self = .assistant(message)
        } else {
            self = .unknown(try JSONObject(from: decoder))
        }
    }

    public func encode(to encoder: Encoder) throws {
        if case .user(let message) = self {
            try message.encode(to: encoder)
        } else if case .assistant(let message) = self {
            try message.encode(to: encoder)
        } else if case .unknown(let fields) = self {
            try fields.encode(to: encoder)
            return
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(role, forKey: .role)
    }
}
