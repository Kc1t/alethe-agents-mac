import AletheIntegrations
import Foundation

extension PlaybooksDraft {
    public static let limitKeys = ["criticalThreshold", "stopAt"]

    public var books: [Book] {
        (root["playbooks"]?.objectValue ?? [:]).map { entry in
            let fields = entry.value.objectValue
            let phases = fields?["phases"]?.arrayValue ?? []
            return Book(id: entry.key, name: fields?["name"]?.stringValue ?? entry.key,
                        goal: fields?["goal"]?.stringValue,
                        steps: phases.enumerated().compactMap { Self.step($0.offset, $0.element.objectValue) })
        }
    }

    static func step(_ index: Int, _ phase: OrderedJSONObject?) -> Step? {
        guard let phase, let id = phase["id"]?.stringValue else { return nil }
        let tier = PlaybookShape.some(phase["tier"]?.stringValue) ?? "standard"
        return Step(id: index, phase: id, title: phase["role"]?.stringValue ?? id,
                    isLead: phase["who"]?.stringValue == "lead", tier: tier,
                    readOnly: phase["readOnly"]?.boolValue ?? false, does: phase["does"]?.stringValue)
    }

    public mutating func setLimit(_ key: String, _ value: Int) {
        guard Self.limitKeys.contains(key) else { return }
        let clamped = OrderedJSON.integer(min(max(value, 1), 100))
        let profile = activeProfile
        guard profile != "base", var profiles = root["profiles"]?.objectValue,
              var fields = profiles[profile]?.objectValue else {
            root["quota"] = .object(Self.setting(root["quota"], key, clamped))
            return
        }
        fields["quota"] = .object(Self.setting(fields["quota"], key, clamped))
        profiles[profile] = .object(fields)
        root["profiles"] = .object(profiles)
    }

    public mutating func setOnBothCritical(_ value: String) {
        guard Self.allLow.contains(value) else { return }
        root["quota"] = .object(Self.setting(root["quota"], "onBothCritical", .string(value)))
    }

    public mutating func setBudgetWarnAt(_ value: Int) {
        root["budget"] = .object(Self.setting(root["budget"], "warnAt", .integer(min(max(value, 1), 100))))
    }

    public mutating func setTier(_ tier: String, book: String, step: Int) {
        guard Self.tiers.contains(tier) else { return }
        editPhase(book, step) { $0["tier"] = .string(tier) }
    }

    public mutating func setReadOnly(_ readOnly: Bool, book: String, step: Int) {
        editPhase(book, step) { $0["readOnly"] = .bool(readOnly) }
    }

    private mutating func editPhase(_ book: String, _ step: Int, _ edit: (inout OrderedJSONObject) -> Void) {
        guard var books = root["playbooks"]?.objectValue, var fields = books[book]?.objectValue,
              var phases = fields["phases"]?.arrayValue, phases.indices.contains(step),
              var phase = phases[step].objectValue else { return }
        edit(&phase)
        phases[step] = .object(phase)
        fields["phases"] = .array(phases)
        books[book] = .object(fields)
        root["playbooks"] = .object(books)
    }

    static func setting(_ value: OrderedJSON?, _ key: String, _ replacement: OrderedJSON) -> OrderedJSONObject {
        var object = value?.objectValue ?? [:]
        object[key] = replacement
        return object
    }
}
