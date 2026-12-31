import AletheDesign
import SwiftUI

struct HomeTile<Content: View>: View {
    var vacant = false
    @ViewBuilder let content: Content
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.size(11))
        content
            .foregroundStyle(theme[.fgFaint])
            .frame(width: metrics.size(38), height: metrics.size(38))
            .background(vacant ? .clear : theme[.fg].opacity(0.06), in: shape)
            .overlay {
                if vacant {
                    shape.strokeBorder(theme[.borderStrong],
                                       style: StrokeStyle(lineWidth: metrics.size(1), dash: [3, 3]))
                }
            }
    }
}
