#if DEBUG
import AletheModel
import Foundation

extension TestSeeds {
    static func seedParityFixture(_ name: String, into doc: inout WorkspaceDocument) {
        let clients = doc.addGroup(name: "Clientes", color: .purple)
        let payments = doc.addProject(name: "App de Pagamentos", folder: "/private/tmp", color: .orange,
                                      in: .group(clients))
        let orbit = doc.addProject(name: "Orbit Pod", folder: "/private/tmp", color: .teal, in: .group(clients))
        let acme = doc.addProject(name: "Acme", folder: "/private/tmp", color: .green)
        for tab in [PaneTab(agent: "claude", title: "claude"), PaneTab(agent: "codex", title: "codex"),
                    PaneTab(agent: "shell", title: "servidor")] {
            doc.addPane(to: payments, tab: tab)
        }
        doc.addPane(to: orbit, tab: PaneTab(agent: "shell", title: "main"))
        doc.addPane(to: acme, tab: PaneTab(agent: "claude", title: "main"))
        if name == "parityChatWide" {
            let wide = doc.addProject(name: "Conversa", folder: "/private/tmp", color: .blue)
            doc.addPane(to: wide, content: .chat(conversationId: "parity-chat"))
            doc.openWebProject(wide)
            return
        }
        if name == "parityChat" {
            for chat in ["parity-chat", "parity-empty"] {
                doc.addPane(to: orbit, content: .chat(conversationId: chat))
            }
        }
        for project in name == "parityChat" ? [acme, payments, orbit] : [acme, orbit, payments] {
            doc.close(project)
            doc.openWebProject(project)
        }
    }

    static func seedParity(into preferences: inout PreferencesDocument) {
        let root = URL(filePath: UserDefaults.standard.string(forKey: "AletheDataRoot") ?? "/private/tmp")
        let quiet = root.appending(path: "quiet-agent")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let scripted = FileManager.default.fileExists(atPath: quiet.path)
        if !scripted { try? Data("#!/bin/sh\nexec sleep 600\n".utf8).write(to: quiet) }
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: quiet.path)
        preferences.cliPaths = ["claude": quiet.path, "codex": quiet.path]
        preferences.features.set(.orchestrator, on: true)
        let scale = UserDefaults.standard.double(forKey: "AletheUITestScale")
        if scale > 0 { preferences.uiScale = scale }
        preferences.displayName = "Kc"
    }
}
#endif
