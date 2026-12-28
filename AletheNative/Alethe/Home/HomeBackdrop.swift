import AletheDesign
import AletheModel
import SwiftUI

@MainActor @Observable final class HomeStage {
    static let space = "home.stage"

    private(set) var squares = HomeSquares()
    private(set) var width: CGFloat = 0
    private(set) var height: CGFloat = 0
    private var stage = HomeSquares.Stage(size: .zero, floor: 0, content: .zero)
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func place(content: CGRect, scale: CGFloat) {
        update { $0.content = content.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)) }
    }

    func place(floor: CGFloat, scale: CGFloat) { update { $0.floor = floor / scale } }

    func place(size: CGSize, scale: CGFloat) {
        update { $0.size = CGSize(width: size.width / scale, height: size.height / scale) }
    }

    func beat() { squares.beat(now: now) }

    func point(_ location: CGPoint?, scale: CGFloat) {
        let position = location.flatMap { location -> HomeSquares.Position? in
            let point = CGPoint(x: location.x / scale, y: location.y / scale)
            return point.y <= stage.size.height ? HomeSquares.position(at: point, width: width) : nil
        }
        if !squares.isLit(position) { squares.light(position) }
    }

    private func update(_ change: (inout HomeSquares.Stage) -> Void) {
        var next = stage
        change(&next)
        guard next != stage else { return }
        stage = next
        width = next.size.width
        height = next.size.height
        guard next.size.width > 0, next.floor > 0, !next.content.isEmpty else { return }
        squares.arrange(next, now: now)
    }
}

struct HomeBackdrop: View {
    let stage: HomeStage
    @Environment(\.metrics) private var metrics
    @Environment(\.scenePhase) private var scenePhase
    @State private var isOnScreen = true

    private var isRunning: Bool { isOnScreen && !metrics.reducesMotion && scenePhase == .active }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(stage.squares.squares) { square in
                let origin = HomeSquares.origin(of: square.position, width: stage.width)
                if origin.x > -HomeSquares.side, origin.x < stage.width {
                    HomeSquareView(square: square)
                        .opacity(HomeSquares.fade(at: origin.y, height: stage.height))
                        .offset(x: metrics.size(origin.x), y: metrics.size(origin.y))
                }
            }
        }
        .clipped()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { stage.place(size: $0, scale: metrics.scale) }
        .onScrollVisibilityChange(threshold: 0.01) { isOnScreen = $0 }
        .task(id: isRunning) {
            guard isRunning else { return }
            var delay = HomeSquares.resumeDelay
            while (try? await Task.sleep(for: .seconds(delay))) != nil {
                stage.beat()
                delay = HomeSquares.beatDelay()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HomeSquareView: View {
    let square: HomeSquares.Square
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    private var isShown: Bool { square.isOn || square.light != nil }
    private var isHot: Bool { square.light == .hot }

    var body: some View {
        RoundedRectangle(cornerRadius: metrics.size(20))
            .fill(theme[.bg].mix(with: theme[.fg], by: tint, in: .device))
            .overlay {
                AgentLogo(agent: square.logo, size: HomeSquares.logoSide, templateColor: theme[.fg])
                    .opacity(isHot ? (square.isBehind ? 0.5 : 1) : square.showsLogo ? 0.8 : 0)
                    .scaleEffect(isHot ? 1.12 : square.showsLogo ? 1 : 0.5)
            }
            .frame(width: metrics.size(HomeSquares.side), height: metrics.size(HomeSquares.side))
            .opacity(isShown ? 1 : 0)
            .scaleEffect(isShown ? 1 : 0.6)
            .animation(metrics.reducesMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: duration), value: square)
    }

    private var tint: Double {
        if isHot { return square.isBehind ? 0.08 : 0.11 }
        if square.light == .near { return square.isBehind ? 0.04 : 0.07 }
        return square.showsLogo ? 0.06 : 0.04
    }

    private var duration: Double {
        if isHot { return 0.12 }
        return square.light == .near ? 0.22 : 0.9
    }
}
