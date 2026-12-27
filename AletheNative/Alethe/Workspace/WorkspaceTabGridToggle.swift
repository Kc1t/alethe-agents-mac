import AletheDesign
import AletheModel
import SwiftUI

struct WorkspaceTabGridToggle: View {
    let project: ProjectID
    let hovering: Bool
    @AppStorage(ProjectGridTabsVisibility.key) private var shownGridTabs = ""
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var inside = false

    private var shown: Bool { ProjectGridTabsVisibility.isShown(project, in: shownGridTabs) }

    var body: some View {
        let label: LocalizedStringKey = shown ? "projectGrid.web.tabsOff" : "projectGrid.web.tabsOn"
        Button { shownGridTabs = ProjectGridTabsVisibility.toggled(project, in: shownGridTabs) } label: {
            WebIcon("square.grid.2x2").webProfileSized(10)
                .foregroundStyle(theme[shown || inside ? .fg : .fgFaint])
                .frame(width: metrics.size(hovering ? 16 : 0), height: metrics.size(16))
                .background(theme[.bgSunken].opacity(inside ? 1 : 0),
                            in: RoundedRectangle(cornerRadius: metrics.radius(.sm)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside = $0 }
        .clipped()
        .opacity(hovering ? 1 : 0)
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier("workspaceTabs.gridTabs")
    }
}

struct WorkspaceTabGridItem: View {
    let project: ProjectID
    @AppStorage(ProjectGridTabsVisibility.key) private var shownGridTabs = ""

    var body: some View {
        Button(ProjectGridTabsVisibility.isShown(project, in: shownGridTabs)
            ? LocalizedStringKey("projectGrid.web.tabsOff") : "projectGrid.web.tabsOn") {
            shownGridTabs = ProjectGridTabsVisibility.toggled(project, in: shownGridTabs)
        }
    }
}
