import AletheChat
import AppKit
import Foundation

@MainActor
struct ChatPaneCommands {
    let actions: ChatPaneActions
    var snapshot: ChatSessionSnapshot?
    var choices: ChatOptionChoices?
    var catalog: ChatClaudeCatalog?
    var skills: [ChatSkill] = []
    var orchestrates = false
    var onNew: @MainActor () -> Void
    var onTools: @MainActor () -> Void
    var onHistory: @MainActor () -> Void
    var onInsert: @MainActor (String) -> Void
    var onReload: @MainActor () async -> Void

    private var conversation: ChatConversation? { snapshot?.conversation }
    private var agent: ChatAgent { actions.agent }

    var all: [ChatSlashCommand] {
        let local = start + options + tools + conversationCommands + places + ending
        return local + agentCommands(besides: Set(local.flatMap(\.names))) + skillCommands
    }

    private var start: [ChatSlashCommand] {
        let onNew = onNew
        return [
            command("new", "chat.slash.new") { _ in onNew() },
            command("clear", "chat.slash.clear", aliases: ["reset"]) { _ in onNew() },
        ]
    }

    private var options: [ChatSlashCommand] {
        guard let choices, let session = actions.session else { return [] }
        var commands = [pick("model", "chat.slash.model", from: choices.models) { model in
            Task { await session.setModel(model) }
        }]
        if !choices.efforts.isEmpty {
            commands.append(pick("effort", "chat.slash.effort", from: choices.efforts) { level in
                Task { await session.setEffort(level) }
            })
        }
        commands.append(pick("permissions", "chat.slash.permissions", from: choices.modes,
                             aliases: agent == .codex ? ["approvals", "mode"] : ["mode"]) { mode in
            Task { await session.setPermissionMode(ChatPermissionMode(rawValue: mode)) }
        })
        commands.append(command("plan", "chat.slash.plan") { _ in
            Task { await session.setPermissionMode(.plan) }
        })
        return commands
    }

    private var tools: [ChatSlashCommand] {
        let actions = actions, onTools = onTools, onHistory = onHistory, onReload = onReload
        var commands: [ChatSlashCommand] = []
        if orchestrates {
            commands.append(command("orchestrate", "chat.slash.orchestrate",
                                    hint: "chat.slash.orchestrateHint") { task in
                let typed = task.trimmingCharacters(in: .whitespacesAndNewlines)
                actions.send(String(localized: "chat.slash.orchestratePrompt") + "\n\n"
                    + (typed.isEmpty ? String(localized: "chat.slash.orchestrateThis") : typed))
            })
        }
        commands.append(command("mcp", "chat.slash.tools", aliases: ["agents", "skills", "help"]) { _ in onTools() })
        if agent == .claude, !actions.folder.isEmpty {
            commands.append(command("reload-plugins", "chat.slash.reloadPlugins") { _ in
                actions.reloadPlugins(then: onReload)
            })
        }
        commands.append(command("resume", "chat.slash.resume") { _ in onHistory() })
        return commands
    }

    private var conversationCommands: [ChatSlashCommand] {
        guard let conversation else { return [] }
        let actions = actions, onInsert = onInsert
        var commands = [command("rename", "chat.slash.rename", hint: "chat.slash.renameHint") { name in
            Task { await actions.session?.rename(name) }
        }]
        if !conversation.messages.isEmpty {
            commands.append(command("export", "chat.slash.export") { _ in ChatTerminalActions.export(conversation) })
        }
        if let prompt = ChatRewind.lastPrompt(conversation), snapshot?.live.busy == false {
            commands.append(command("rewind", "chat.slash.rewind") { _ in
                actions.rewind(to: prompt.id, insert: onInsert)
            })
        }
        if agent == .codex, let compact = actions.compact {
            commands.append(command("compact", "chat.slash.compact") { _ in compact() })
        }
        return commands
    }

    private var places: [ChatSlashCommand] {
        let actions = actions
        let folder = actions.folder
        let login = ChatSlashCommand(name: "login", detail: format("chat.slash.login", ChatText.name(agent))) { _ in
            actions.signIn()
        }
        guard !folder.isEmpty else { return [login] }
        return [
            login,
            command("code", "chat.slash.code") { _ in
                OpenInActions.vsCode(folder, launchers: actions.environment.launchers)
            },
            command("folder", "chat.slash.folder") { _ in OpenInActions.revealInFinder(folder) },
            command("shell", "chat.slash.shell") { _ in actions.quickShell() },
        ]
    }

    private var ending: [ChatSlashCommand] {
        let actions = actions
        var commands: [ChatSlashCommand] = []
        if let reply = lastReply {
            commands.append(command("copy", "chat.copyReply") { _ in actions.copy(reply) })
        }
        guard let conversation else { return commands }
        commands.append(command("exit", "chat.slash.exit", aliases: ["quit"]) { _ in
            Task { await actions.session?.release() }
        })
        if conversation.sessionId != nil, conversation.projectId != nil {
            commands.append(command("terminal", "chat.more.openInTerminal") { _ in actions.openInTerminal() })
        }
        return commands
    }

    private func agentCommands(besides local: Set<String>) -> [ChatSlashCommand] {
        let actions = actions
        return ChatSlash.agentCommands(catalog?.commands ?? [], local: local, terminal: true).map { entry in
            guard ChatSlash.terminalOnly.contains(entry.name) else {
                return ChatSlashCommand(name: entry.name, detail: entry.description, hint: entry.argumentHint)
            }
            return ChatSlashCommand(name: entry.name, detail: format("chat.slash.inTerminal", entry.description),
                                    hint: entry.argumentHint) { value in
                actions.runInTerminal(ChatSlash.terminalInput(entry.name, value),
                                      withSession: ChatSlash.sessionInTerminal.contains(entry.name))
            }
        }
    }

    private var skillCommands: [ChatSlashCommand] {
        guard agent == .codex else { return [] }
        return skills.map { ChatSlashCommand(name: $0.name, detail: $0.description, insert: "$\($0.name) ") }
    }

    private var lastReply: String? {
        guard let last = conversation?.messages.last(where: { $0.role == "assistant" }),
              case .assistant(let reply) = last else { return nil }
        let text = reply.blocks.compactMap { block -> String? in
            guard case .text(let part) = block else { return nil }
            return part.text
        }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private func command(_ name: String, _ detail: String.LocalizationValue, aliases: [String] = [],
                         hint: String.LocalizationValue? = nil,
                         run: @escaping @MainActor (String) -> Void) -> ChatSlashCommand {
        ChatSlashCommand(name: name, aliases: aliases, detail: String(localized: detail),
                         hint: hint.map { String(localized: $0) }, run: run)
    }

    private func pick(_ name: String, _ detail: String.LocalizationValue, from options: [ChatMenuOption],
                      aliases: [String] = [], use: @escaping @MainActor (String) -> Void) -> ChatSlashCommand {
        let actions = actions
        return ChatSlashCommand(name: name, aliases: aliases, detail: String(localized: detail),
                                options: options) { value in
            let typed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if let option = options.first(where: { $0.value == value }) ?? ChatOptions.pick(options, value) {
                use(option.value)
            } else if !typed.isEmpty {
                actions.toast(format("chat.slash.noMatch", typed, name))
            }
        }
    }
}
