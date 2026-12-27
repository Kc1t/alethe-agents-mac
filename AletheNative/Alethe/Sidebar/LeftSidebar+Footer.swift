import AletheDesign
import AletheModel
import SwiftUI

extension LeftSidebar {
    private var arrangedProject: Project? {
        guard environment.workspace?.document.isShowingAgents != true, let project = selectedProject,
              project.visiblePanes.count >= 2 else { return nil }
        return project
    }

    private func modeLabel(_ mode: PaneLayoutMode) -> some View {
        Label { Text(mode.title) } icon: {
            WebIcon(mode.symbol, lucide: mode == .spotlight ? "panels-top-left" : nil).webProfileSized(14)
        }
    }

    var webFooter: some View {
        VStack(spacing: 0) {
            if let project = arrangedProject {
                HStack(spacing: metrics.size(8)) {
                    ViewThatFits(in: .horizontal) {
                        Text("leftSidebar.organization")
                            .textCase(.uppercase)
                            .font(metrics.font(size: 10, weight: .semibold))
                            .tracking(metrics.size(0.6))
                            .foregroundStyle(theme[.fgFaint])
                            .fixedSize()
                        theme[.bg].opacity(0).frame(width: metrics.size(0), height: metrics.size(0))
                    }
                    FocusExpandSlot(side: 26, spacing: metrics.size(8))
                    HStack(spacing: metrics.size(metrics.style == .clean ? 1 : 2)) {
                        ForEach(PaneLayoutMode.allCases, id: \.self) { mode in
                            Button {
                                environment.workspace?.update { $0.setLayoutMode(mode, for: project.id) }
                            } label: {
                                modeLabel(mode)
                            }
                            .buttonStyle(AletheSidebarSizeLayoutStyle(isSelected: project.layout == mode))
                            .help(Text(mode.title))
                            .accessibilityIdentifier("leftSidebar.layout.\(mode.rawValue)")
                            .accessibilityAddTraits(project.layout == mode ? .isSelected : [])
                        }
                    }
                    .fixedSize()
                    .padding(metrics.size(metrics.style == .clean ? 0 : 2))
                    .background(theme[.bgElevated].opacity(metrics.style == .clean ? 0 : 1),
                                in: RoundedRectangle(cornerRadius: metrics.style == .clean ? 0 : metrics.radius(.md)))
                    .overlay(RoundedRectangle(cornerRadius: metrics.radius(.md))
                        .strokeBorder(theme[.border].opacity(metrics.style == .clean ? 0 : 1),
                                      lineWidth: metrics.size(1)))
                }
                .padding(.horizontal, metrics.size(metrics.style == .clean ? 10 : 12))
                .padding(.top, metrics.size(metrics.style == .clean ? 4 : 8))
                .padding(.bottom, metrics.size(metrics.style == .clean ? 4 : 10))
                .frame(minHeight: metrics.style == .clean ? metrics.size(40) : nil)
                .overlay(alignment: .top) { if metrics.style != .clean { rule } }
            }
            SidebarNowPlaying()
            SidebarUpdateChip()
            SidebarWebProfile()
        }
    }

    var footer: some View {
        VStack(spacing: 0) {
            if let project = arrangedProject {
                HStack(spacing: metrics.space(.xs)) {
                    Text("leftSidebar.organization")
                        .font(metrics.font(.caption))
                    FocusExpandSlot(side: 24, spacing: metrics.space(.xs))
                    ForEach(PaneLayoutMode.allCases, id: \.self) { mode in
                        Button {
                            environment.workspace?.update { $0.setLayoutMode(mode, for: project.id) }
                        } label: {
                            modeLabel(mode)
                        }
                        .buttonStyle(AletheIconButtonStyle(side: 24, isOn: project.layout == mode))
                        .help(Text(mode.title))
                        .accessibilityIdentifier("leftSidebar.layout.\(mode.rawValue)")
                        .accessibilityAddTraits(project.layout == mode ? .isSelected : [])
                    }
                }
                .padding(metrics.space(.s))
            }
            SidebarNowPlaying()
            ProfileToolbarMenu(sidebar: true)
        }
    }
}
