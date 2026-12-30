import Foundation

extension AppEnvironment {
    var hasModalOpen: Bool { editorRequest != nil || terminalImages != nil || !WebDialogCenter.shared.queue.isEmpty }
}
