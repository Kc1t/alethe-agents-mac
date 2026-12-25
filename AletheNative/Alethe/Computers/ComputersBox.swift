import AletheDesign
import SwiftUI

struct ComputersBox<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) { content }
            .padding(metrics.size(12)).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: metrics.size(8))
                .stroke(theme[.borderSubtle], lineWidth: metrics.size(1)))
    }
}
