import AletheFoundation
import Foundation

public enum ChatBlock: Hashable, Sendable {
    case text(ChatTextBlock)
    case thinking(ChatThinkingBlock)
    case tool(ChatToolBlock)
    case plan(ChatPlanBlock)
    case notice(ChatNoticeBlock)
    case unknown(JSONObject)

    public var kind: String {
        if case .text = self { return "text" }
        if case .thinking = self { return "thinking" }
        if case .tool = self { return "tool" }
        if case .plan = self { return "plan" }
        if case .notice = self { return "notice" }
        guard case .unknown(let fields) = self else { return "" }
        return fields["kind"]?.stringValue ?? ""
    }
}

extension ChatBlock: Codable {
    private enum CodingKeys: String, CodingKey { case kind }

    private static let readers: [String: @Sendable (Decoder) throws -> ChatBlock] = [
        "text": { .text(try ChatTextBlock(from: $0)) },
        "thinking": { .thinking(try ChatThinkingBlock(from: $0)) },
        "tool": { .tool(try ChatToolBlock(from: $0)) },
        "plan": { .plan(try ChatPlanBlock(from: $0)) },
        "notice": { .notice(try ChatNoticeBlock(from: $0)) },
    ]

    public init(from decoder: Decoder) throws {
        let kind = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(String.self, forKey: .kind)
        guard let read = kind.flatMap({ Self.readers[$0] }), let block = try? read(decoder) else {
            self = .unknown(try JSONObject(from: decoder))
            return
        }
        self = block
    }

    public func encode(to encoder: Encoder) throws {
        if case .unknown(let fields) = self {
            try fields.encode(to: encoder)
            return
        }
        try payload.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
    }

    private var payload: any Encodable {
        if case .text(let block) = self { return block }
        if case .thinking(let block) = self { return block }
        if case .tool(let block) = self { return block }
        if case .plan(let block) = self { return block }
        if case .notice(let block) = self { return block }
        return [String: String]()
    }
}
