import AletheDesign
import SwiftUI

struct HomeSheetClose: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark").font(metrics.font(size: 12, weight: .medium))
                .foregroundStyle(theme[.fgMuted])
                .frame(width: metrics.size(28), height: metrics.size(28)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel(Text("common.close"))
    }
}
