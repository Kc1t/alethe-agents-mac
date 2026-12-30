import AletheDesign
import SwiftUI

struct ChatSmallButtonStyle: ButtonStyle {
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        ChatSmallButtonBody(label: configuration.label, active: active)
    }
}

private struct ChatSmallButtonBody<Content: View>: View {
    let label: Content
    let active: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics
    @State private var hovering = false

    var body: some View {
        let lit = active || hovering
        let shape = RoundedRectangle(cornerRadius: metrics.radius(.sm))
        label
            .font(metrics.font(size: 11))
            .foregroundStyle(theme[lit ? .fg : .fgMuted])
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, metrics.size(7))
            .frame(height: metrics.size(22))
            .background(theme[.panelHover].opacity(lit ? 1 : 0), in: shape)
            .overlay(shape.strokeBorder(theme[.borderSubtle], lineWidth: metrics.size(1)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}
