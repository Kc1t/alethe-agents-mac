import SwiftUI

public struct HomeQuickSendStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        HomeQuickSendBody(configuration: configuration)
    }
}

private struct HomeQuickSendBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    private var active: Bool { enabled && (hovering || configuration.isPressed) }

    var body: some View {
        configuration.label
            .foregroundStyle(theme[.accentOn])
            .frame(width: metrics.size(32), height: metrics.size(32))
            .background(theme[active ? .accentStrong : .accent], in: RoundedRectangle(cornerRadius: metrics.size(8)))
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovering = $0 }
            .animation(metrics.reducesMotion ? nil : Motion.quick.animation, value: active)
    }
}
