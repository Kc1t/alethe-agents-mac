import Foundation

public struct ChatMenuOption: Hashable, Sendable, Identifiable {
    public var value: String
    public var label: String
    public var detail: String

    public var id: String { value }

    public init(value: String, label: String, detail: String = "") {
        self.value = value
        self.label = label
        self.detail = detail
    }
}

public enum ChatOptions {
    public static let claudeFallbackEfforts = ["low", "medium", "high", "xhigh", "max"]
    public static let codexFallbackEfforts = ["low", "medium", "high"]
    public static let modes: [ChatPermissionMode] = [.standard, .acceptEdits, .plan, .bypassPermissions]
    private static let claudePrefix = "Claude "

    public static func mode(after current: ChatPermissionMode) -> ChatPermissionMode {
        let index = modes.firstIndex(of: current) ?? 1
        return modes[(index + 1) % modes.count]
    }

    public static func claudeModels(_ models: [ChatCatalogModel]) -> [ChatMenuOption] {
        models.map { model in
            let name = model.displayName.hasPrefix(claudePrefix)
                ? String(model.displayName.dropFirst(claudePrefix.count)) : model.displayName
            return ChatMenuOption(value: model.value, label: name, detail: model.description ?? model.value)
        }
    }

    public static func including(_ current: String, in options: [ChatMenuOption]) -> [ChatMenuOption] {
        guard !current.isEmpty, !options.contains(where: { $0.value == current }) else { return options }
        return options + [ChatMenuOption(value: current, label: ChatFormat.modelLabel(current), detail: current)]
    }

    public static func claudeEfforts(model: String, catalog: [ChatCatalogModel]?) -> [String] {
        guard let catalog else { return claudeFallbackEfforts }
        let wanted = bare(model)
        let match = catalog.first { bare($0.value) == wanted || bare($0.resolvedModel ?? "") == wanted }
        guard let match else { return claudeFallbackEfforts }
        return match.supportedEffortLevels ?? []
    }

    public static func match(_ options: [ChatMenuOption], _ query: String) -> [ChatMenuOption] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return options }
        return options.filter { option in
            [option.value, option.label, option.detail].contains { $0.lowercased().contains(needle) }
        }
    }

    public static func pick(_ options: [ChatMenuOption], _ value: String) -> ChatMenuOption? {
        let needle = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return nil }
        let exact = options.first { $0.value.lowercased() == needle || $0.label.lowercased() == needle }
        let matches = match(options, value)
        return exact ?? (matches.count == 1 ? matches.first : nil)
    }

    static func bare(_ model: String) -> String {
        guard model.hasSuffix("]"), let open = model.firstIndex(of: "[") else { return model.lowercased() }
        return String(model[..<open]).lowercased()
    }
}
