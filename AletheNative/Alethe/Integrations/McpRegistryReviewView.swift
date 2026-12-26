import AletheDesign
import AletheIntegrations
import SwiftUI

struct McpRegistryReviewView: View {
    @Binding var review: McpRegistryReview?
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if let current = review {
            VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                Text("mcp.registry.review.title").font(metrics.font(.footnote).weight(.semibold))
                row("mcp.registry.review.origin", current.origin)
                row("mcp.registry.review.name", current.title)
                row("mcp.registry.review.version", current.version)
                if let repository = current.repository {
                    HStack(alignment: .firstTextBaseline, spacing: metrics.space(.s)) {
                        Text("mcp.registry.review.repository").foregroundStyle(theme[.textSecondary])
                        Link(destination: repository) { Text(verbatim: repository.absoluteString) }
                    }
                    .font(metrics.font(.caption))
                }
                Toggle(isOn: acknowledged) {
                    Text("mcp.registry.review.acknowledgement").font(metrics.font(.caption))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("mcp.registry.review.acknowledge")
            }
            .padding(metrics.space(.m))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.radius(.md)))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mcp.registry.review")
        }
    }

    private var acknowledged: Binding<Bool> {
        Binding(get: { review?.acknowledged ?? false }, set: { review?.acknowledged = $0 })
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: metrics.space(.s)) {
            Text(label).foregroundStyle(theme[.textSecondary])
            Text(verbatim: value).textSelection(.enabled)
        }
        .font(metrics.font(.caption))
    }
}
