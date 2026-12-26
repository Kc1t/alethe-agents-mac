import AletheChat
import AletheModel
import AletheTerminal
import AppKit
import SwiftUI

extension AppEnvironment {
    func showChatLink(_ url: URL, cwd: String, project: Project) {
        let remote = ChatMedia.isRemote(url)
        if remote, NSEvent.modifierFlags.contains(.command) {
            NSWorkspace.shared.open(url)
            return
        }
        guard remote || url.isFileURL || url.scheme == nil else {
            NSWorkspace.shared.open(url)
            return
        }
        let printed = remote ? url.absoluteString : ChatMedia.localPath(url, cwd: cwd)
        let target = remote ? printed : TerminalLinks.resolvePath(printed, cwd: cwd, home: NSHomeDirectory())
        let host = WebMenuHost.shared
        guard metrics.isWebInterface, let view = host.layerView, let window = view.window,
              window === NSApp.keyWindow else {
            NSWorkspace.shared.open(remote ? url : URL(filePath: target))
            return
        }
        let content = TerminalLinkActions(environment: self, project: project.id, text: printed, target: target,
                                          isURL: remote, fileKind: remote ? nil : TerminalLinks.classify(printed),
                                          availableSize: view.bounds.size)
        host.present(at: linkMenuPoint(in: view, window: window), content: AnyView(content), usesDefaultChrome: false)
        host.presentation?.capturesKeyboard = false
    }
}

extension View {
    func chatLinks(_ environment: AppEnvironment, project: Project, cwd: String) -> some View {
        self.environment(\.openURL, OpenURLAction { url in
            MainActor.assumeIsolated { environment.showChatLink(url, cwd: cwd, project: project) }
            return .handled
        })
        .environment(\.chatFolder, cwd)
    }
}
