import SwiftUI

public struct AletheSidebarSizeLayoutStyle: ButtonStyle {
    let isSelected: Bool
    @Environment(\.metrics) private var metrics

    public init(isSelected: Bool) { self.isSelected = isSelected }

    @ViewBuilder public func makeBody(configuration: Configuration) -> some View {
        if metrics.isWebInterface && metrics.style == .clean { SidebarSizeLayoutButton(configuration: configuration,
            isSelected: isSelected) } else {
            AletheSidebarMotionTabStyle(isSelected: isSelected, layout: true)
                .makeBody(configuration: configuration)
        }
    }
}

private struct SidebarSizeLayoutButton: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(metrics.font(size: 14))
            .foregroundStyle(theme[isSelected || hovering ? .fg : .fgMuted])
            .frame(width: metrics.size(24), height: metrics.size(24))
            .background(theme[.panelHover].opacity(isSelected ? 1 : 0),
                        in: RoundedRectangle(cornerRadius: metrics.size(4)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(Motion.SidebarEffect.layout.animation(reduceMotion: metrics.reducesMotion), value: hovering)
    }
}

public struct AletheSidebarSizeSpinner: View {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    private var side: CGFloat { metrics.style == .clean ? 13 : 14 }

    private var isPaused: Bool { metrics.reducesMotion || scenePhase == .background }

    public var body: some View {
        SpinnerLayerView(look: SpinnerLook(pattern: .web, color: theme.nsColor(.statusWorking),
                                           side: metrics.size(side), glow: metrics.size(2), isStill: isPaused))
            .contentShape(Rectangle())
    }
}
