import AletheIntegrations
import Foundation

public struct PlaybooksDraftError: Error, Equatable, Sendable {
    public let message: String
}

public struct PlaybooksDraft: Sendable, Equatable {
    public struct Profile: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let summary: String?
    }

    public struct Step: Sendable, Equatable, Identifiable {
        public let id: Int
        public let phase: String
        public let title: String
        public let isLead: Bool
        public let tier: String
        public let readOnly: Bool
        public let does: String?
    }

    public struct Book: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let goal: String?
        public let steps: [Step]
    }

    public struct Limits: Sendable, Equatable {
        public let criticalThreshold: Int
        public let stopAt: Int
        public let onBothCritical: String
        public let budgetWarnAt: Int
    }

    public static let tiers = ["cheap", "standard", "strong"]
    public static let allLow = ["ask", "run-cheapest", "block"]
    static let fallbackProfiles: OrderedJSONObject = ["base": ["name": "Base", "summary": "The tiers as written."]]

    public internal(set) var root: OrderedJSONObject

    public init(text: String) throws(PlaybooksDraftError) {
        let scalars = Array(text.unicodeScalars)
        let skipped = scalars.starts(with: ["\r", "\n"]) ? 2 : scalars.first == "\n" ? 1 : 0
        let document: OrderedJSON
        do throws(PlaybooksYAMLError) {
            document = try PlaybooksYAML.parse(PlaybooksYAML.string(scalars.dropFirst(skipped)))
        } catch {
            throw PlaybooksDraftError(message: error.description)
        }
        guard let root = document.objectValue, let books = root["playbooks"]?.objectValue else {
            throw PlaybooksDraftError(message: "the file has no playbooks mapping")
        }
        for book in books {
            let phases = book.value.objectValue?["phases"]?.arrayValue
            guard let phases, phases.allSatisfy({ $0.objectValue?["id"]?.stringValue != nil }) else {
                throw PlaybooksDraftError(message: "playbook \(book.key) needs a phases list with an id on every phase")
            }
        }
        self.root = root
    }

    public var yaml: String { PlaybooksYAML.emit(.object(root)) }

    private var profileTable: OrderedJSONObject { root["profiles"]?.objectValue ?? Self.fallbackProfiles }

    public var profiles: [Profile] {
        profileTable.map { entry in
            let fields = entry.value.objectValue
            return Profile(id: entry.key, name: fields?["name"]?.stringValue ?? entry.key,
                           summary: fields?["summary"]?.stringValue)
        }
    }

    public var activeProfile: String {
        let named = root["profile"]?.stringValue.flatMap { profileTable[$0] == nil ? nil : $0 }
        return named ?? profileTable.keys.first ?? "base"
    }

    public mutating func selectProfile(_ id: String) {
        guard profileTable[id] != nil else { return }
        root["profile"] = .string(id)
    }

    public var limits: Limits {
        var quota: OrderedJSONObject = ["criticalThreshold": 80, "stopAt": 95, "onBothCritical": "ask"]
        for entry in root["quota"]?.objectValue ?? [:] { quota[entry.key] = entry.value }
        for entry in profileTable[activeProfile]?.objectValue?["quota"]?.objectValue ?? [:] {
            quota[entry.key] = entry.value
        }
        let budget = root["budget"]?.objectValue?["warnAt"]?.intValue ?? 80
        return Limits(criticalThreshold: quota["criticalThreshold"]?.intValue ?? 80,
                      stopAt: quota["stopAt"]?.intValue ?? 95,
                      onBothCritical: quota["onBothCritical"]?.stringValue ?? "ask", budgetWarnAt: budget)
    }
}
