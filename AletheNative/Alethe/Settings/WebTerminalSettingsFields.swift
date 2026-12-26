import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct ShellPathField: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    private var path: String? { environment.preferences?.document.shellPath }

    var body: some View {
        HStack(spacing: metrics.size(10)) {
            Text(verbatim: path ?? String(localized: "settings.shell.auto"))
                .font(metrics.monoFont(size: 11)).foregroundStyle(theme[path == nil ? .fgMuted : .fg])
                .lineLimit(1).truncationMode(.middle).help(path ?? "")
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("settings.shell.set") {
                let panel = NSOpenPanel()
                panel.title = String(localized: "settings.shell.pick")
                panel.canChooseDirectories = false
                panel.allowsMultipleSelection = false
                guard panel.runModal() == .OK, let url = panel.url else { return }
                environment.preferences?.update { $0.shellPath = url.path }
            }
            if path != nil {
                Button("settings.shell.reset") { environment.preferences?.update { $0.shellPath = nil } }
            }
        }
    }
}

struct TerminalFontField: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var draft = ""
    @FocusState private var focused: Bool
    private static let fallback = "Cascadia Mono, Consolas, \"Courier New\", monospace"

    var body: some View {
        TextField(text: $draft, prompt: Text(verbatim: Self.fallback)) {
            Text("settings.web.reference.prefs.terminalFontFamily")
        }
            .focused($focused)
            .onSubmit(commit)
            .onChange(of: focused) { _, now in if !now { commit() } }
            .onAppear { draft = environment.preferences?.document.terminalFontFamily ?? "" }
    }

    private func commit() {
        let next = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let stored: String? = next.isEmpty || next == Self.fallback ? nil : next
        draft = stored ?? ""
        guard stored != environment.preferences?.document.terminalFontFamily else { return }
        environment.preferences?.update { $0.terminalFontFamily = stored }
    }
}
