import AletheIntegrations

public struct LinkedComputerStatus: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var platform: String
    public var isOnline: Bool
    public var allowsControl: Bool?

    public init(id: String, name: String, platform: String, isOnline: Bool, allowsControl: Bool? = nil) {
        self.id = id
        self.name = name
        self.platform = platform
        self.isOnline = isOnline
        self.allowsControl = allowsControl
    }

    var json: OrderedJSON {
        var object: OrderedJSONObject = ["computer": .string(id), "name": .string(name), "platform": .string(platform)]
        object["online"] = .bool(isOnline)
        object["allowsControl"] = allowsControl.map { .bool($0) }
        return .object(object)
    }
}

public struct LinkedComputerAnswer: Hashable, Sendable {
    public var name: String
    public var reply: OrderedJSON

    public init(name: String, reply: OrderedJSON) {
        self.name = name
        self.reply = reply
    }
}

public protocol LinkedComputerCalls: Sendable {
    var thisComputer: (name: String, platform: String) { get }
    func statuses() async -> [LinkedComputerStatus]
    func call(_ computer: String, tool: String, arguments: OrderedJSONObject) async throws -> LinkedComputerAnswer
}
