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
        guard metrics.isWebInterface, let view = host.layerView, let window = view.window else {
            NSWorkspace.shared.open(remote ? url : URL(filePath: target))
            return
        }
        let mouse = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let y = view.isFlipped ? mouse.y : view.bounds.height - mouse.y
        let offset = metrics.size(6)
        let below = y + offset
        let top = below + metrics.size(276) <= view.bounds.height - metrics.size(10)
            ? below : max(metrics.size(10), y - metrics.size(276) - offset)
        let content = TerminalLinkActions(environment: self, project: project.id, text: printed, target: target,
                                          isURL: remote, fileKind: remote ? nil : TerminalLinks.classify(printed),
                                          availableSize: view.bounds.size)
        host.present(at: CGPoint(x: mouse.x + offset, y: top), content: AnyView(content), usesDefaultChrome: false)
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
