import AletheDesign
import AletheModel
import SwiftUI

struct HomeReportSheet: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var idea = false
    @State private var text = ""
    @State private var steps = ""

    private var url: URL? {
        HomeReport.url(text: text, steps: steps, version: SidebarNativeRelease.installedVersion,
                       fallback: String(localized: "home.report.unknownSteps"), idea: idea)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(12)) {
            HStack {
                Text("home.report.button").font(metrics.font(size: 16, weight: .semibold))
                Spacer()
                HomeSheetClose()
            }
            Picker("home.report.type", selection: $idea) {
                Text("home.report.bug").tag(false)
                Text("home.report.idea").tag(true)
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
            field(idea ? "home.report.ideaQuestion" : "home.report.what", text: $text, height: 90)
            if !idea { field("home.report.steps", text: $steps, height: 65) }
            HStack(spacing: metrics.size(6)) {
                Text("home.report.privacy")
                Spacer()
                if !idea { Text(verbatim: "Alethe \(SidebarNativeRelease.installedVersion) · macOS") }
            }.font(metrics.font(.footnote)).foregroundStyle(theme[.fgFaint])
            HStack {
                Button("home.report.continue") { if let url { openURL(url) } }
                    .buttonStyle(AletheButtonStyle(.primary)).disabled(url == nil)
                Spacer()
                Button("home.report.existing") {
                    if let url = URL(string: HomeReport.issues) { openURL(url) }
                }.buttonStyle(.plain)
            }
        }
        .font(metrics.font(size: 13))
        .padding(metrics.size(22)).frame(width: metrics.size(590))
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>, height: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: metrics.radius(.md))
        return VStack(alignment: .leading, spacing: metrics.size(6)) {
            Text(title)
            TextEditor(text: text)
                .scrollContentBackground(.hidden).scrollIndicators(.never)
                .padding(.horizontal, metrics.size(6)).padding(.vertical, metrics.size(8))
                .frame(height: metrics.size(height))
                .background(theme[.bgSunken], in: shape)
                .overlay(shape.strokeBorder(theme[.borderStrong], lineWidth: metrics.size(1)))
                .accessibilityLabel(Text(title))
        }
    }
}
