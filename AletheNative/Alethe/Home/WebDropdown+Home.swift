import AletheDesign
import SwiftUI

struct HomeChoiceTrigger: ViewModifier {
    let open: Bool
    @State private var hovering = false
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .font(metrics.font(size: 13))
            .foregroundStyle(theme[.fgMuted])
            .padding(.horizontal, metrics.size(8)).frame(height: metrics.size(30))
            .background(open || hovering ? theme[.panelHover] : .clear,
                        in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}
