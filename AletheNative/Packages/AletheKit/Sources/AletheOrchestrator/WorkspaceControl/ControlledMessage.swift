import AletheIntegrations

public struct ControlledMessage: Hashable, Sendable {
    static let characterLimit = 8_000

    public var role: String
    public var text: String

    public init(role: String, text: String) {
        self.role = role
        self.text = text
    }

    var json: OrderedJSON {
        let isCut = text.count > Self.characterLimit
        return ["role": .string(role), "text": .string(isCut ? text.prefix(Self.characterLimit) + "\n[cut]" : text)]
    }
}
