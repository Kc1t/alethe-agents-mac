import AletheDesign
import SwiftUI

struct OnboardingUsageStep: View {
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.space(.l)) {
            OnboardingStepTitle(title: "onboarding.usage.title", subtitle: "onboarding.usage.subtitle")
            UsageAccessRows().toggleStyle(OnboardingUsageToggleStyle())
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.usage")
    }
}

private struct OnboardingUsageToggleStyle: ToggleStyle {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: metrics.size(14)) {
            VStack(alignment: .leading, spacing: metrics.size(3)) {
                Group(subviews: configuration.label) { labels in
                    ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                        label.font(metrics.font(size: index == 0 ? 12.5 : 11))
                            .foregroundStyle(theme[index == 0 ? .fg : .fgMuted])
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: configuration.$isOn) { EmptyView() }
                .labelsHidden().toggleStyle(.switch).tint(theme[.accent]).fixedSize()
        }
    }
}
