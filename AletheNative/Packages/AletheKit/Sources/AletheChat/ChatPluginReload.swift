import AletheFoundation

public enum ChatPluginReload: Hashable, Sendable {
    case reloaded(plugins: Int, errors: Int)
    case notRunning
    case busy
    case failed(String)

    static let request: JSONObject = ["subtype": .string("reload_plugins"), "refuse_if_busy": .bool(true)]
    private static let claudeBusy = "reload_plugins_busy"

    init(_ reply: ChatControlReply) {
        if reply.notRunning {
            self = .notRunning
        } else if let response = reply.response {
            self = .reloaded(plugins: response["plugins"]?.arrayValue?.count ?? 0,
                             errors: response["error_count"]?.intValue ?? 0)
        } else if reply.failureCode == Self.claudeBusy {
            self = .busy
        } else {
            self = .failed(reply.failure ?? "")
        }
    }
}

extension ChatSession {
    public func reloadPlugins() async -> ChatPluginReload {
        ChatPluginReload(await control(ChatPluginReload.request))
    }
}
