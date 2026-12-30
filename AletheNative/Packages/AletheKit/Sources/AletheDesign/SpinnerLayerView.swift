import AppKit
import SwiftUI

struct SpinnerLook: Equatable {
    let pattern: SpinnerPattern
    let color: NSColor
    let side: CGFloat
    let glow: CGFloat
    let isStill: Bool
}

struct SpinnerLayerView: NSViewRepresentable {
    let look: SpinnerLook

    func makeNSView(context: Context) -> SpinnerDotsView { SpinnerDotsView(look: look) }

    func updateNSView(_ view: SpinnerDotsView, context: Context) { view.look = look }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SpinnerDotsView, context: Context) -> CGSize? {
        CGSize(width: look.side, height: look.side)
    }
}

final class SpinnerDotsView: NSView {
    private static let clockOrigin: CFTimeInterval = 1
    private static let frameRate = CAFrameRateRange(minimum: 8, maximum: 30, preferred: 24)

    var look: SpinnerLook {
        didSet { if look != oldValue { draw() } }
    }

    init(look: SpinnerLook) {
        self.look = look
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("SpinnerDotsView is only created in code") }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { draw() }
    }

    private func draw() {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayers = look.pattern.dots.map(dotLayer)
        layer.shadowColor = look.color.cgColor
        layer.shadowRadius = look.glow
        layer.shadowOffset = .zero
        layer.shadowOpacity = 1
        CATransaction.commit()
    }

    private func dotLayer(_ dot: SpinnerPattern.Dot) -> CALayer {
        let side = look.side * look.pattern.dotSide
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.position = CGPoint(x: dot.center.x * look.side, y: dot.center.y * look.side)
        layer.cornerRadius = side / 2
        layer.backgroundColor = look.color.cgColor
        layer.opacity = Float(dot.rest)
        guard let delay = dot.delay, !look.isStill, window != nil else { return layer }
        layer.add(turn("opacity", look.pattern.steps.map(\.alpha), delay: delay), forKey: "opacity")
        layer.add(turn("transform.scale", look.pattern.steps.map(\.scale), delay: delay), forKey: "scale")
        return layer
    }

    private func turn(_ keyPath: String, _ values: [Double], delay: Double) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.calculationMode = .discrete
        animation.setValue((0...values.count).map { Double($0) / Double(values.count) }, forKey: "keyTimes")
        animation.duration = look.pattern.cycle
        animation.beginTime = Self.clockOrigin + delay
        animation.repeatCount = .infinity
        animation.preferredFrameRateRange = Self.frameRate
        return animation
    }
}
