import AletheFoundation
import Foundation

public struct ChatCatalogError: Error, Hashable, Sendable, CustomStringConvertible {
    public static let noAnswer = ChatCatalogError("claude did not answer")

    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

enum ChatCatalogStep: Hashable, Sendable {
    case askServers
    case askServersAgain
    case finished
}

struct ChatCatalogReading: Hashable, Sendable {
    static let initRequest = "init"
    static let mcpRequest = "mcp"
    static let pollLimit = 6

    private(set) var initialize: JSONObject?
    private(set) var servers: [ChatMcpServer] = []
    private(set) var polls = 0

    mutating func receive(_ event: JSONObject) -> ChatCatalogStep? {
        guard event["type"]?.stringValue == "control_response" else { return nil }
        let response = event["response"]?.objectValue ?? [:]
        let body = response["response"]?.objectValue ?? [:]
        let requestId = response["request_id"]?.stringValue
        if requestId == Self.initRequest {
            initialize = body
            return .askServers
        }
        guard requestId == Self.mcpRequest else { return nil }
        servers = ChatMcp.servers(body)
        polls += 1
        let pending = servers.contains { $0.status == ChatMcpServer.pending }
        return pending && polls < Self.pollLimit ? .askServersAgain : .finished
    }

    static func request(_ id: String, _ subtype: String) -> JSONObject {
        ClaudeChatReplies.control(id, ["subtype": .string(subtype)])
    }
}

public enum ChatCatalogReader {
    public static let deadline: Duration = .seconds(25)
    public static let pollWait: Duration = .milliseconds(1_500)
    private static let plannerVariable = "ALETHE_PLANNER"

    public static func read(_ program: ChatProgram, folder: String, deadline: Duration = deadline,
                            pollWait: Duration = pollWait) async throws(ChatCatalogError) -> ChatClaudeCatalog {
        var program = program
        program.environment.removeValue(forKey: plannerVariable)
        let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
        let directory = isFolder(folder) ? folder : home
        let process: ChatProcess
        do {
            process = try ChatProcess.start(program, arguments: arguments(in: directory), directory: directory)
        } catch {
            throw ChatCatalogError("claude did not start: \(error.description)")
        }
        let timer = Task {
            try? await Task.sleep(for: deadline)
            process.terminate()
        }
        defer {
            timer.cancel()
            process.terminate()
        }
        do {
            try process.write(ChatCatalogReading.request(ChatCatalogReading.initRequest, "initialize"))
        } catch {
            throw ChatCatalogError.noAnswer
        }
        let reading = await follow(process, pollWait: pollWait)
        guard let initialize = reading.initialize else { throw ChatCatalogError.noAnswer }
        return ChatClaudeCatalog(initialize: initialize, mcp: reading.servers)
    }

    private static func follow(_ process: ChatProcess, pollWait: Duration) async -> ChatCatalogReading {
        var reading = ChatCatalogReading()
        for await output in process.output {
            guard case .event(let event) = output, let step = reading.receive(event) else { continue }
            if step == .finished { break }
            if step == .askServersAgain { try? await Task.sleep(for: pollWait) }
            let asked = try? process.write(ChatCatalogReading.request(ChatCatalogReading.mcpRequest, "mcp_status"))
            if asked == nil { break }
        }
        return reading
    }

    static func arguments(in directory: String) -> [String] {
        let conversation = ChatConversation(id: "catalog", agent: .claude, title: "", cwd: directory, model: "",
                                            createdAt: 0)
        return ChatLaunch.claudeArguments(ChatLaunchOptions(conversation: conversation))
    }

    private static func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
