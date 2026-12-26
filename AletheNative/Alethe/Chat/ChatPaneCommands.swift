import AletheChat
import AppKit
import Foundation

@MainActor
struct ChatPaneCommands {
    var snapshot: ChatSessionSnapshot?
    var choices: ChatOptionChoices?
    var catalog: ChatClaudeCatalog?
    var session: ChatSession?
    var folder: String
    var onNew: () -> Void
    var onTools: () -> Void

    var all: [ChatSlashCommand] {
        let local = start + options + tools
        let names = Set(local.flatMap(\.names))
        let listed = ChatSlash.agentCommands(catalog?.commands ?? [], local: names).map { command in
            ChatSlashCommand(name: command.name, detail: command.description, hint: command.argumentHint)
        }
        return local + listed
    }

    private var start: [ChatSlashCommand] {
        let onNew = onNew
        return [
            ChatSlashCommand(name: "new", detail: String(localized: "chat.slash.new")) { _ in onNew() },
            ChatSlashCommand(name: "clear", aliases: ["reset"], detail: String(localized: "chat.slash.clear")) { _ in
                onNew()
            },
        ]
    }

    private var options: [ChatSlashCommand] {
        guard let choices, let session, let conversation = snapshot?.conversation else { return [] }
        let model = ChatSlashCommand(name: "model", detail: String(localized: "chat.slash.model"),
                                     options: choices.models) { value in
            Self.apply(choices.models, value) { picked in Task { await session.setModel(picked) } }
        }
        var commands = [model]
        if !choices.efforts.isEmpty {
            commands.append(ChatSlashCommand(name: "effort", detail: String(localized: "chat.slash.effort"),
                                             options: choices.efforts) { value in
                Self.apply(choices.efforts, value) { level in Task { await session.setEffort(level) } }
            })
        }
        let aliases = conversation.agent == .codex ? ["approvals", "mode"] : ["mode"]
        commands.append(ChatSlashCommand(name: "permissions", aliases: aliases,
                                         detail: String(localized: "chat.slash.permissions"),
                                         options: choices.modes) { value in
            Self.apply(choices.modes, value) { mode in
                Task { await session.setPermissionMode(ChatPermissionMode(rawValue: mode)) }
            }
        })
        commands.append(ChatSlashCommand(name: "plan", detail: String(localized: "chat.slash.plan")) { _ in
            Task { await session.setPermissionMode(.plan) }
        })
        return commands
    }

    private var tools: [ChatSlashCommand] {
        let onTools = onTools
        var commands = [
            ChatSlashCommand(name: "mcp", aliases: ["agents", "skills", "help"],
                             detail: String(localized: "chat.slash.tools")) { _ in onTools() },
        ]
        if !folder.isEmpty {
            let url = URL(filePath: folder)
            commands.append(ChatSlashCommand(name: "folder", detail: String(localized: "chat.slash.folder")) { _ in
                _ = NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path(percentEncoded: false))
            })
        }
        if let reply = lastReply {
            commands.append(ChatSlashCommand(name: "copy", detail: String(localized: "chat.slash.copy")) { _ in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(reply, forType: .string)
            })
        }
        if let session {
            let detail = String(localized: "chat.slash.exit")
            commands.append(ChatSlashCommand(name: "exit", aliases: ["quit"], detail: detail) { _ in
                Task { await session.release() }
            })
        }
        return commands
    }

    private var lastReply: String? {
        let messages = snapshot?.conversation.messages ?? []
        guard let last = messages.last(where: { $0.role == "assistant" }), case .assistant(let reply) = last else {
            return nil
        }
        let text = reply.blocks.compactMap { block -> String? in
            guard case .text(let part) = block else { return nil }
            return part.text
        }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func apply(_ options: [ChatMenuOption], _ value: String, _ use: (String) -> Void) {
        guard let picked = ChatOptions.pick(options, value) else { return }
        use(picked.value)
    }
}
