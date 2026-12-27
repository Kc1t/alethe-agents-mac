import AletheDesign
import AletheFoundation
import AppKit
import SwiftUI

extension Notification.Name {
    static let aletheOpenTitleBarNews = Notification.Name("alethe.openTitleBarNews")
    static let aletheCloseTitleBarNews = Notification.Name("alethe.closeTitleBarNews")
}

struct WebTitleBarNewsKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct WebWindowMenu: View {
    let close: () -> Void
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openSettings) private var openSettings
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            row("sidebar.menu.preferences", "gearshape") { openSettings() }
            if environment.features.isOn(.browser), let project = environment.workspace?.document.workspace.selectedProjectID {
                row("menu.addBrowser", "globe") { environment.editorRequest = .addBrowser(project) }
                    .accessibilityIdentifier("chrome.mainMenu.addBrowser")
            }
            row("titlebar.remote", "antenna.radiowaves.left.and.right") { environment.editorRequest = .remotePairing }
            row("titlebar.menu.audit", "exclamationmark.shield") { environment.editorRequest = .diagnostics }
            #if DEBUG
            row("themePicker.title", "sun.max") { environment.editorRequest = .themePicker }
                .accessibilityIdentifier("chrome.mainMenu.pickTheme")
            row("menu.redoOnboarding", "arrow.triangle.2.circlepath") { environment.editorRequest = .onboarding }
                .accessibilityIdentifier("chrome.mainMenu.redoOnboarding")
            #endif
            row(environment.workspace?.document.workspace.flat == true ? "menu.groupByProject"
                : "titlebar.menu.flat", "square.stack.3d.up") {
                environment.workspace?.update { $0.workspace.flat.toggle() }
            }
            separator
            row("settings.data.openFolder", "folder.fill") { environment.openDataFolder() }
            row("titlebar.menu.spawnLog", "doc.text") {
                guard let directory = environment.diagnostics.logsDirectory else { return }
                let file = directory.appending(path: Diagnostics.spawnLogName)
                if FileManager.default.fileExists(atPath: file.path) {
                    NSWorkspace.shared.open(file)
                } else {
                    NSWorkspace.shared.open(directory)
                }
            }
            row("titlebar.menu.logs", "scroll") { environment.diagnostics.openLogsFolder() }
            row("menu.help.exportLogs", "doc.zipper") { environment.diagnostics.exportLogs() }
            separator
            row("settings.data.export", "square.and.arrow.down") {
                environment.editorRequest = .dataManagement(.exportBackup)
            }
            row("settings.data.import", "square.and.arrow.up") {
                environment.editorRequest = .dataManagement(.importBackup)
            }
            separator
            row("titlebar.menu.reset", "trash", role: .destructive) {
                environment.editorRequest = .dataManagement(.reset)
            }
            row("titlebar.menu.erase", "trash", role: .destructive) {
                environment.editorRequest = .dataManagement(.erase)
            }
        }
        .buttonStyle(AletheTitleBarMenuRowStyle())
        .padding(metrics.size(4))
        .frame(width: metrics.size(248))
        .modifier(AletheTitleBarSurface())
        .onExitCommand(perform: close)
    }

    private var separator: some View {
        theme[.border].frame(height: metrics.size(1))
            .padding(.horizontal, metrics.size(2)).padding(.vertical, metrics.size(4))
    }

    private func row(_ title: LocalizedStringKey, _ symbol: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role) { close(); action() } label: {
            HStack(spacing: metrics.size(8)) {
                WebIcon(symbol).resizable().scaledToFit()
                    .frame(width: metrics.size(14), height: metrics.size(14))
                Text(title)
            }
        }
    }
}
