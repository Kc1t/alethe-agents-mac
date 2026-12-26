import AletheFoundation
import Foundation

public enum PaneContent: Hashable, Sendable {
    case terminal
    case markdown(path: String)
    case image(path: String)
    case video(path: String)
    case diff(path: String?, staged: Bool, repoRoot: String? = nil)
    case web(url: String, options: WebPaneOptions)
    case graphify
    case orchestrator
    case chat(conversationId: String)
    case worker(jobId: String, plannerId: String?)
    case unknown(kind: String, fields: JSONObject)

    public enum Kind: String, Codable, CaseIterable, Sendable {
        case terminal, markdown, image, video, diff, web, graphify, orchestrator, chat, worker, unknown

        public static var known: [Kind] { allCases.filter { $0 != .unknown } }
    }

    public var kind: Kind {
        fileKind ?? toolKind
    }

    private var fileKind: Kind? {
        if case .markdown = self {
            return .markdown
        } else if case .image = self {
            return .image
        } else if case .video = self {
            return .video
        } else if case .diff = self {
            return .diff
        }
        return nil
    }

    private var toolKind: Kind {
        if case .terminal = self {
            return .terminal
        } else if case .web = self {
            return .web
        } else if case .graphify = self {
            return .graphify
        } else if case .orchestrator = self {
            return .orchestrator
        } else if case .chat = self {
            return .chat
        } else if case .worker = self {
            return .worker
        }
        return .unknown
    }

    public var chatConversationId: String? {
        guard case .chat(let conversationId) = self else { return nil }
        return conversationId
    }

    public var workerJobId: String? {
        guard case .worker(let jobId, _) = self else { return nil }
        return jobId
    }

    public var kindName: String {
        guard case .unknown(let name, _) = self else { return kind.rawValue }
        return name
    }

    public var isUnknown: Bool { kind == .unknown }

    public var isTerminal: Bool { self == .terminal }

    public var diffRepoRoot: String? {
        guard case .diff(_, _, let repoRoot) = self else { return nil }
        return repoRoot
    }

    public var filePath: String? {
        if case .markdown(let path) = self {
            return path
        } else if case .image(let path) = self {
            return path
        } else if case .video(let path) = self {
            return path
        } else {
            return nil
        }
    }

    public static func forFile(_ rawPath: String) -> PaneContent? {
        let path = rawPath.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #":\d+(:\d+)?$"#, with: "", options: .regularExpression)
        let fileExtension = (path as NSString).pathExtension.lowercased()
        if ["mp4", "m4v", "mov", "avi", "mkv", "webm", "ogv"].contains(fileExtension) { return .video(path: path) }
        if ["png", "jpg", "jpeg", "gif", "webp", "bmp", "avif", "ico", "svg"].contains(fileExtension) { return .image(path: path) }
        if ["md", "markdown", "mdx"].contains(fileExtension) { return .markdown(path: path) }
        return nil
    }
}

extension PaneContent: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, path, url, staged, repoRoot, options, chatConversationId, workerJobId, workerPlannerId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = try container.decode(String.self, forKey: .kind)
        guard let matchedValue = Kind(rawValue: name), matchedValue != .unknown else {
            self = .unknown(kind: name, fields: try JSONObject(from: decoder))
            return
        }
        let path = try container.decodeIfPresent(String.self, forKey: .path)
        if case .terminal = matchedValue {
            self = .terminal
        } else if case .markdown = matchedValue {
            self = .markdown(path: path ?? "")
        } else if case .image = matchedValue {
            self = .image(path: path ?? "")
        } else if case .video = matchedValue {
            self = .video(path: path ?? "")
        } else if case .diff = matchedValue {
            self = .diff(path: path, staged: try container.decodeIfPresent(Bool.self, forKey: .staged) ?? false,
                         repoRoot: try container.decodeIfPresent(String.self, forKey: .repoRoot))
        } else if case .web = matchedValue {
            self = .web(url: try container.decodeIfPresent(String.self, forKey: .url) ?? "",
                        options: try container.decodeIfPresent(WebPaneOptions.self, forKey: .options) ?? WebPaneOptions())
        } else {
            self = try Self.decodeTool(matchedValue, from: container)
        }
    }

    private static func decodeTool(_ kind: Kind,
                                   from container: KeyedDecodingContainer<CodingKeys>) throws -> PaneContent {
        if case .graphify = kind { return .graphify }
        if case .worker = kind {
            return .worker(jobId: try container.decodeIfPresent(String.self, forKey: .workerJobId) ?? "",
                           plannerId: try container.decodeIfPresent(String.self, forKey: .workerPlannerId))
        }
        guard case .chat = kind else { return .orchestrator }
        return .chat(conversationId: try container.decodeIfPresent(String.self, forKey: .chatConversationId) ?? "")
    }

    public func encode(to encoder: Encoder) throws {
        if case .worker(let jobId, let plannerId) = self {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(Kind.worker, forKey: .kind)
            try container.encode(jobId, forKey: .workerJobId)
            try container.encodeIfPresent(plannerId, forKey: .workerPlannerId)
            return
        }
        if case .chat(let conversationId) = self {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(Kind.chat, forKey: .kind)
            try container.encode(conversationId, forKey: .chatConversationId)
            return
        }
        guard case .unknown(let name, let fields) = self else {
            try encodeKnown(to: encoder)
            return
        }
        var object = fields
        object["kind"] = .string(name)
        try object.encode(to: encoder)
    }

    private func encodeKnown(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        if case .terminal = self {
        } else if case .graphify = self {
        } else if case .orchestrator = self {
        } else if case .markdown(let path) = self {
            try container.encode(path, forKey: .path)
        } else if case .image(let path) = self {
            try container.encode(path, forKey: .path)
        } else if case .video(let path) = self {
            try container.encode(path, forKey: .path)
        } else if case .diff(let path, let staged, let repoRoot) = self {
            try container.encodeIfPresent(path, forKey: .path)
            if staged { try container.encode(true, forKey: .staged) }
            try container.encodeIfPresent(repoRoot, forKey: .repoRoot)
        } else {
            guard case .web(let url, let options) = self else {
                preconditionFailure("Unexpected enum case")
            }
            try container.encode(url, forKey: .url)
            if options != WebPaneOptions() { try container.encode(options, forKey: .options) }
        }
    }
}
