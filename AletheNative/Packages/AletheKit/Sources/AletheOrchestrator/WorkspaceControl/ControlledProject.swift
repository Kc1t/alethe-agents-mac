import AletheIntegrations
import Foundation

public struct ControlledDescription: Hashable, Sendable {
    public var text: String
    public var writtenAt: Date?

    public init(text: String, writtenAt: Date? = nil) {
        self.text = text
        self.writtenAt = writtenAt
    }

    func add(to object: inout OrderedJSONObject) {
        object["description"] = .string(text)
        object["describedAt"] = writtenAt.map { .string($0.formatted(.iso8601)) }
    }
}

public struct ControlledGrid: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var description: ControlledDescription?

    public init(id: String, name: String, description: ControlledDescription? = nil) {
        self.id = id
        self.name = name
        self.description = description
    }

    var json: OrderedJSON {
        var object: OrderedJSONObject = ["gridId": .string(id), "name": .string(name)]
        description?.add(to: &object)
        return .object(object)
    }
}

public struct ControlledProject: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var folder: String
    public var description: ControlledDescription?
    public var grids: [ControlledGrid] = []
    public var terminals: [ControlledTerminal]

    public init(id: String, name: String, folder: String, terminals: [ControlledTerminal] = []) {
        self.id = id
        self.name = name
        self.folder = folder
        self.terminals = terminals
    }

    func grid(_ reference: String) -> ControlledGrid? {
        grids.first { $0.id == reference } ?? grids.first { $0.name.caseInsensitiveCompare(reference) == .orderedSame }
    }

    func json(caller: String) -> OrderedJSON {
        var object: OrderedJSONObject = [
            "projectId": .string(id),
            "name": .string(name),
            "folder": .string(folder),
        ]
        description?.add(to: &object)
        object["grids"] = grids.isEmpty ? nil : .array(grids.map(\.json))
        object["terminals"] = .array(terminals.map { $0.json(caller: caller) })
        return .object(object)
    }
}
