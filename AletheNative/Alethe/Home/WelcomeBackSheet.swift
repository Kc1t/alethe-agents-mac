import AletheDesign
import AletheFoundation
import AletheModel
import SwiftUI

struct WelcomeBackSheet: View {
    let welcome: WelcomeBack
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var nativeDismiss
    @Environment(\.modalsM2Close) private var closeOverlay
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        if metrics.isWebInterface { webBody } else { nativeBody }
    }

    private var webBody: some View {
        VStack(spacing: 0) {
            avatar(side: 104)
                .padding(metrics.size(14))
                .background(theme[.panel], in: Circle())
                .overlay(Circle().strokeBorder(theme[.border], lineWidth: metrics.size(1)))
                .padding(.bottom, metrics.size(18))
            Text(verbatim: day)
                .font(metrics.font(size: 12, weight: .semibold)).textCase(.uppercase)
                .foregroundStyle(theme[.fgMuted])
                .padding(.bottom, metrics.size(12))
            Text(verbatim: greeting)
                .font(metrics.font(size: 40, weight: .bold)).tracking(metrics.size(-2))
                .foregroundStyle(theme[.fg])
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(verbatim: subtitle)
                .font(metrics.font(size: 14)).foregroundStyle(theme[.fgMuted])
                .lineSpacing(metrics.size(5)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: metrics.size(380))
                .padding(.top, metrics.size(14))
                .accessibilityIdentifier("welcome.subtitle")
            HStack(spacing: metrics.size(10)) {
                Button(action: dismiss) { wide("welcome.skip") }
                    .buttonStyle(AletheButtonStyle()).frame(width: metrics.size(161))
                Button(action: dismiss) { wide("welcome.start") }
                    .buttonStyle(AletheButtonStyle(.primary)).frame(width: metrics.size(209))
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("welcome.start")
            }
            .padding(.top, metrics.size(24))
        }
        .padding(.horizontal, metrics.size(32))
        .padding(.top, metrics.size(38)).padding(.bottom, metrics.size(28))
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { closeButton }
        .background(theme[.bgElevated], in: RoundedRectangle(cornerRadius: metrics.size(24)))
        .overlay(RoundedRectangle(cornerRadius: metrics.size(24))
            .strokeBorder(theme[.border], lineWidth: metrics.size(1)))
        .onExitCommand(perform: dismiss)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("welcome")
    }

    private var closeButton: some View {
        Button(action: dismiss) {
            WebIcon("xmark").resizable().scaledToFit()
                .frame(width: metrics.size(16), height: metrics.size(16))
        }
        .buttonStyle(AletheIconButtonStyle(side: 32))
        .accessibilityLabel(Text("editor.cancel"))
        .accessibilityIdentifier("editor.cancel")
        .padding(metrics.size(16))
    }

    private var nativeBody: some View {
        VStack(spacing: metrics.space(.l)) {
            avatar(side: 56)
            Text(verbatim: day)
                .font(metrics.font(.footnote).weight(.semibold))
                .foregroundStyle(theme[.textSecondary])
            Text(verbatim: greeting)
                .font(metrics.font(.title1))
            Text(verbatim: subtitle)
                .foregroundStyle(theme[.textSecondary])
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("welcome.subtitle")
            HStack(spacing: metrics.space(.m)) {
                Button("welcome.skip", action: dismiss)
                    .keyboardShortcut(.cancelAction)
                Button("welcome.start", action: dismiss)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("welcome.start")
            }
            .padding(.top, metrics.space(.s))
        }
        .padding(metrics.space(.huge))
        .frame(width: metrics.size(420))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("welcome")
    }

    private func avatar(side: CGFloat) -> some View {
        SidebarCoverImage(source: environment.preferences?.document.profileImageUrl ?? "", side: side,
                          cornerRadius: side / 2) {
            Image("DefaultProfile").resizable()
        }
        .accessibilityHidden(true)
    }

    private func wide(_ title: LocalizedStringKey) -> some View {
        Text(title).lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, metrics.size(5))
    }

    private func dismiss() {
        if let closeOverlay { closeOverlay() } else { nativeDismiss() }
    }

    private var day: String { format("welcome.day", welcome.day, AppIdentity.productName) }

    private var greeting: String {
        let name = environment.preferences?.document.displayName ?? ""
        return format("welcome.greeting", name.isEmpty ? environment.activeProfileName : name)
    }

    private var subtitle: String {
        guard let from = welcome.updatedFrom else { return String(localized: "welcome.subtitle") }
        return format("welcome.updated", AppEnvironment.appVersion, from)
    }
}
