import AletheModel
import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class SidebarPickModel {
    static let shared = SidebarPickModel()
    private(set) var pick = SidebarPick()

    func toggle(_ id: PaneID) { pick.toggle(id) }
    func clear() { if !pick.panes.isEmpty { pick.clear() } }

    static var commandHeld: Bool { NSEvent.modifierFlags.contains(.command) }
}

struct SidebarPickedMenu: View {
    let actions: SidebarActions
    @Environment(AppEnvironment.self) private var environment

    private var picked: [PaneID] { SidebarPickModel.shared.pick.panes }

    var body: some View {
        SidebarMenuButton(LocalizedStringKey(format("sidebar.web.openPickedTogether", picked.count)),
                          symbol: "square.grid.2x2") {
            let panes = picked
            actions.workspace.update { $0.openPanesTogether(panes) }
            SidebarPickModel.shared.clear()
            environment.showingHome = false
        }
        SidebarMenuButton(LocalizedStringKey(format("sidebar.web.addPickedToCurrent", picked.count)),
                          symbol: "plus") {
            let panes = picked
            actions.workspace.update { $0.addPanesToCurrent(panes) }
            SidebarPickModel.shared.clear()
            environment.showingHome = false
        }
        WebMenuDivider()
        SidebarMenuButton("sidebar.web.clearPicked", symbol: "xmark") { SidebarPickModel.shared.clear() }
    }
}

struct SidebarRowKeys: ViewModifier {
    let activate: () -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @FocusState private var focused: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if metrics.isWebInterface {
            content
                .focusable(interactions: .activate)
                .focused($focused)
                .focusEffectDisabled()
                .overlay {
                    if focused, SidebarNaming.shared.item == nil {
                        RoundedRectangle(cornerRadius: metrics.radius(.md))
                            .strokeBorder(theme[.accent], lineWidth: metrics.size(2))
                            .allowsHitTesting(false)
                    }
                }
                .onKeyPress(keys: [.return, .space], phases: .down) { press in
                    guard press.modifiers.isEmpty, SidebarNaming.shared.item == nil else { return .ignored }
                    activate()
                    return .handled
                }
        } else { content }
    }
}

struct SidebarTerminalMenu: View {
    let tab: PaneTab
    let project: Project
    let actions: SidebarActions

    var body: some View {
        if let pane = actions.workspace.document.paneHolding(tab.id)?.pane,
           SidebarPickModel.shared.pick.offersMenu(for: pane.id) {
            SidebarPickedMenu(actions: actions)
        } else {
            TabContextMenu(tab: tab, project: project, actions: actions)
        }
    }
}
