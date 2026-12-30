import AletheDesign
import SwiftUI

struct ChatCodeBlock: View {
    let language: String?
    let code: String
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: metrics.size(8)) {
                Text(verbatim: language.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "chat.code.plain"))
                    .font(metrics.monoFont(size: 11))
                    .foregroundStyle(theme[.fgFaint])
                Spacer(minLength: 0)
                ChatCopyButton(text: code, label: "chat.copyCode", titled: true,
                               style: ChatIconButtonStyle(width: 64, height: 22, radius: 5))
            }
            .padding(.leading, metrics.size(12))
            .padding(.trailing, metrics.size(8))
            .frame(height: metrics.size(32))
            ChatRule()
            ScrollView(.horizontal) {
                MarkedText(AttributedString(code))
                    .font(metrics.monoFont(size: 12.5))
                    .lineSpacing(metrics.size(4))
                    .foregroundStyle(theme[.fgMuted])
                    .textSelection(.enabled)
                    .fixedSize()
                    .padding(.horizontal, metrics.size(14))
                    .padding(.vertical, metrics.size(12))
            }
            .webScrollStyle()
        }
        .modifier(ChatCard(radius: metrics.radius(.md), fill: .bgSunken))
    }
}
