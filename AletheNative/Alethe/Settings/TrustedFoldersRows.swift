import AletheDesign
import AletheIntegrations
import AppKit
import SwiftUI

struct TrustedFoldersRows: View {
    @Binding var folders: [String]?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var isTooBroad = false

    var body: some View {
        LabeledContent {
            Button("settings.orchestration.trustedFolders.add", action: add)
                .accessibilityIdentifier("settings.orchestration.trustedFolders.add")
        } label: {
            Text("settings.orchestration.trustedFolders")
            Text("settings.orchestration.trustedFolders.detail")
        }
        if isTooBroad {
            Text("settings.orchestration.trustedFolders.tooBroad")
                .foregroundStyle(theme[.statusStopped])
        }
        ForEach(folders ?? [], id: \.self) { folder in
            HStack {
                Text(verbatim: Self.shown(folder))
                    .font(metrics.isWebInterface ? metrics.font(size: 12) : metrics.font(.body))
                Spacer()
                Button("settings.orchestration.trustedFolders.remove", role: .destructive) {
                    folders?.removeAll { $0 == folder }
                }
                .accessibilityIdentifier("settings.orchestration.trustedFolders.remove")
            }
            .accessibilityIdentifier("settings.orchestration.trustedFolders.folder")
        }
    }

    private static func shown(_ folder: String) -> String {
        let home = NSHomeDirectory()
        return folder.hasPrefix(home + "/") ? "~" + folder.dropFirst(home.count) : folder
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let chosen = panel.urls.map { $0.path(percentEncoded: false) }
            .map { $0.count > 1 && $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
        let allowed = chosen.filter { TrustedFolders.canTrust($0) }
        isTooBroad = allowed.count < chosen.count
        folders = (folders ?? []) + allowed
    }
}
