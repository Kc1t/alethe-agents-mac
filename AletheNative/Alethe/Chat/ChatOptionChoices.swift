import AletheChat
import AletheOrchestrator
import Foundation

struct ChatOptionChoices: Equatable {
    private static var effortNames: [String: String.LocalizationValue] {
        [
            "none": "chat.effort.none", "minimal": "chat.effort.minimal", "low": "chat.effort.low",
            "medium": "chat.effort.medium", "high": "chat.effort.high", "xhigh": "chat.effort.xhigh",
            "max": "chat.effort.max",
        ]
    }

    private static var modeNames: [ChatPermissionMode: String.LocalizationValue] {
        [
            .standard: "chat.mode.ask", .acceptEdits: "chat.mode.acceptEdits", .plan: "chat.mode.plan",
            .bypassPermissions: "chat.mode.bypass",
        ]
    }

    private static var claudeModeHints: [ChatPermissionMode: String.LocalizationValue] {
        [
            .standard: "chat.mode.askHint", .acceptEdits: "chat.mode.acceptEditsHint", .plan: "chat.mode.planHint",
            .bypassPermissions: "chat.mode.bypassHint",
        ]
    }

    private static var codexModeHints: [ChatPermissionMode: String.LocalizationValue] {
        [
            .standard: "chat.mode.askCodexHint", .acceptEdits: "chat.mode.acceptEditsCodexHint",
            .plan: "chat.mode.planCodexHint", .bypassPermissions: "chat.mode.bypassCodexHint",
        ]
    }

    var models: [ChatMenuOption]
    var efforts: [ChatMenuOption]
    var modes: [ChatMenuOption]

    init(conversation: ChatConversation, catalog: ChatClaudeCatalog?, codex: [CodexModelOption]?) {
        let agent = conversation.agent
        let listed = agent == .codex ? Self.codexModels(codex) : Self.claudeModels(catalog)
        models = ChatOptions.including(conversation.model, in: listed)
        let levels = agent == .codex
            ? codex?.first(where: { $0.model == conversation.model })?.efforts ?? ChatOptions.codexFallbackEfforts
            : ChatOptions.claudeEfforts(model: conversation.model, catalog: catalog?.models)
        efforts = levels.isEmpty ? [] : [Self.defaultEffort] + levels.map(Self.effort)
        modes = ChatOptions.modes.map { mode in
            let hints = agent == .codex ? Self.codexModeHints : Self.claudeModeHints
            return ChatMenuOption(value: mode.rawValue, label: Self.text(Self.modeNames[mode], mode.rawValue),
                                  detail: Self.text(hints[mode], ""))
        }
    }

    func label(_ options: [ChatMenuOption], _ value: String) -> String {
        options.first { $0.value == value }?.label ?? value
    }

    static func effortName(_ level: String) -> String {
        text(effortNames[level], level)
    }

    private static var defaultEffort: ChatMenuOption {
        ChatMenuOption(value: "", label: String(localized: "chat.effort.default"),
                       detail: String(localized: "chat.effort.defaultHint"))
    }

    private static func effort(_ level: String) -> ChatMenuOption {
        ChatMenuOption(value: level, label: effortName(level))
    }

    private static func claudeModels(_ catalog: ChatClaudeCatalog?) -> [ChatMenuOption] {
        let listed = ChatOptions.claudeModels(catalog?.models ?? [])
        guard listed.isEmpty else { return listed }
        return [
            ChatMenuOption(value: "opus", label: String(localized: "chat.model.opus"),
                           detail: String(localized: "chat.model.opusHint")),
            ChatMenuOption(value: "sonnet", label: String(localized: "chat.model.sonnet"),
                           detail: String(localized: "chat.model.sonnetHint")),
            ChatMenuOption(value: "haiku", label: String(localized: "chat.model.haiku"),
                           detail: String(localized: "chat.model.haikuHint")),
        ]
    }

    private static func codexModels(_ codex: [CodexModelOption]?) -> [ChatMenuOption] {
        let fallback = ChatMenuOption(value: "", label: String(localized: "chat.model.codexDefault"),
                                      detail: String(localized: "chat.model.codexDefaultHint"))
        return [fallback] + (codex ?? []).map { ChatMenuOption(value: $0.model, label: $0.name, detail: $0.model) }
    }

    private static func text(_ key: String.LocalizationValue?, _ fallback: String) -> String {
        key.map { String(localized: $0) } ?? fallback
    }
}
