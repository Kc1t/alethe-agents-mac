import AletheAgents
import AletheDesign
import SwiftUI

struct HandoffScopePicker: View {
    @Binding var scope: Handoff.Scope
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    private static let labels: [Handoff.Scope: LocalizedStringKey] = [
        .full: "handoff.scopeFull",
        .userOnly: "handoff.scopeUserOnly",
    ]
    private static let hints: [Handoff.Scope: LocalizedStringKey] = [
        .full: "handoff.scopeFullHint",
        .userOnly: "handoff.scopeUserOnlyHint",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(6)) {
            Text("handoff.scopeLabel").font(metrics.font(size: 11, weight: .semibold))
                .foregroundStyle(theme[.fgMuted])
            AletheWebChoiceSegments(selection: $scope, options: Handoff.Scope.allCases) { option in
                Text(Self.labels[option] ?? "handoff.scopeFull")
            }
            Text(Self.hints[scope] ?? "handoff.scopeFullHint").font(metrics.font(.caption))
                .foregroundStyle(theme[.textTertiary])
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("handoff.scope")
    }
}
