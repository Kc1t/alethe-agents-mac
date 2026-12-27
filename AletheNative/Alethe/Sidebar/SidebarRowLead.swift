import AletheDesign
import SwiftUI

struct SidebarRowToggle {
    let collapsed: Bool
    let perform: () -> Void
}

extension EnvironmentValues {
    @Entry var sidebarRowToggle: SidebarRowToggle?
    @Entry var sidebarRowHovering = false
}

struct SidebarRowLead<Icon: View>: View {
    @ViewBuilder let icon: () -> Icon
    @Environment(\.sidebarRowToggle) private var toggle
    @Environment(\.sidebarRowHovering) private var hovering
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        let shows = hovering && toggle != nil
        ZStack {
            icon().opacity(shows ? 0 : 1)
            if let toggle {
                Button(action: toggle.perform) {
                    WebIcon("chevron.right").webProfileSized(13)
                        .rotationEffect(.degrees(toggle.collapsed ? 0 : 90))
                        .animation(Motion.SidebarEffect.chevron.animation(reduceMotion: metrics.reducesMotion),
                                   value: toggle.collapsed)
                        .foregroundStyle(theme[.fg])
                        .frame(width: metrics.size(20), height: metrics.size(20))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(shows ? 1 : 0)
                .accessibilityLabel(Text("sidebar.disclosure"))
                .accessibilityValue(Text(toggle.collapsed
                    ? LocalizedStringKey("sidebar.web.collapsed") : "sidebar.web.expanded"))
            }
        }
        .frame(width: metrics.size(16), height: metrics.size(16))
        .animation(.easeInOut(duration: metrics.reducesMotion ? 0 : 0.1), value: shows)
    }
}
