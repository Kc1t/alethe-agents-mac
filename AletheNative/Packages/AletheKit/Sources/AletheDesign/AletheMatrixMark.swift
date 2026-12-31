import AppKit
import SwiftUI

public struct AletheMatrixMark: View {
    public enum Kind: Sendable { case waiting, finished, idle }
    public let kind: Kind
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    public init(_ kind: Kind) { self.kind = kind }

    public var body: some View {
        let indices = kind == .waiting ? [1, 2, 3, 6, 7, 8, 12, 22]
            : kind == .finished ? [9, 13, 17, 16, 10] : [11, 12, 13]
        let dots = indices.map { index in
            SpinnerPattern.Dot(center: CGPoint(x: Double(1 + index % 5 * 3) / 14,
                                                y: Double(1 + index / 5 * 3) / 14),
                               delay: nil, rest: kind == .idle ? 0.4 : 1)
        }
        let pattern = SpinnerPattern(dots: dots, steps: [], cycle: 1, dotSide: 2.0 / 14)
        SpinnerLayerView(look: SpinnerLook(pattern: pattern,
                                          color: NSColor(theme[kind == .waiting ? .statusWaiting : .fg]),
                                          side: metrics.size(14), glow: 0, isStill: true))
            .frame(width: metrics.size(14), height: metrics.size(14)).accessibilityHidden(true)
    }
}
