import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct StartupWaveLook: Equatable {
    let theme: Theme
    let scale: CGFloat
    let isStill: Bool

    init(theme: Theme, metrics: Metrics) {
        self.theme = theme
        scale = metrics.scale
        isStill = metrics.reducesMotion
    }

    var square: NSColor { mix(theme.nsColor(.fg), 0.07) }
    var light: NSColor { mix(green, 0.72) }

    private var green: NSColor {
        let isGray = theme.colors[.statusWorking].map { $0.red == $0.green && $0.green == $0.blue } ?? true
        return (isGray ? ThemeCatalog.builtin.resolved(id: "elite-pure-black") : theme).nsColor(.statusWorking)
    }

    private func mix(_ color: NSColor, _ share: CGFloat) -> NSColor {
        theme.nsColor(.bg).blended(withFraction: share, of: color) ?? color
    }
}

struct StartupWaveView: NSViewRepresentable {
    let look: StartupWaveLook
    let isWaiting: @MainActor () -> Bool

    func makeNSView(context: Context) -> StartupWaveLayerView {
        StartupWaveLayerView(look: look, isWaiting: isWaiting)
    }

    func updateNSView(_ view: StartupWaveLayerView, context: Context) { view.look = look }
}

final class StartupWaveLayerView: NSView {
    private struct Tile {
        let square: StartupWave.Square
        let base = CALayer()
        let light = CALayer()
        let logo = CALayer()
    }

    private static let logoStrength: Float = 0.9
    private static let cornerRadius: CGFloat = 20
    private static let entranceDelay = Duration.milliseconds(200)
    private static let entranceDuration: TimeInterval = 0.18

    var look: StartupWaveLook {
        didSet {
            guard look != oldValue else { return }
            paint()
            needsLayout = true
            if look.isStill != oldValue.isStill { animate() }
        }
    }

    private let isWaiting: @MainActor () -> Bool
    private var entranceTask: Task<Void, Never>?
    private let grid = CALayer()
    private var tiles: [HomeSquares.Position: Tile] = [:]
    private var start = CACurrentMediaTime()

    init(look: StartupWaveLook, isWaiting: @escaping @MainActor () -> Bool) {
        self.look = look
        self.isWaiting = isWaiting
        super.init(frame: .zero)
        wantsLayer = true
        grid.isHidden = true
        layer?.masksToBounds = true
        layer?.addSublayer(grid)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("StartupWaveLayerView is only created in code") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        entranceTask?.cancel()
        guard window != nil else { return }
        start = CACurrentMediaTime()
        paint()
        animate()
        entranceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.entranceDelay)
            guard !Task.isCancelled else { return }
            self?.enter()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        paint()
    }

    override func layout() {
        super.layout()
        withoutImplicitAnimations {
            grid.frame = bounds
            fill()
            let side = HomeSquares.side * look.scale
            let pitch = HomeSquares.pitch * look.scale
            let logoSide = HomeSquares.logoSide * look.scale
            for tile in tiles.values {
                tile.base.bounds = CGRect(x: 0, y: 0, width: side, height: side)
                tile.base.position = CGPoint(x: bounds.midX + CGFloat(tile.square.position.x) * pitch,
                                             y: bounds.midY - CGFloat(tile.square.position.y) * pitch)
                tile.light.frame = tile.base.bounds
                tile.logo.frame = CGRect(x: (side - logoSide) / 2, y: (side - logoSide) / 2,
                                         width: logoSide, height: logoSide)
                for layer in [tile.base, tile.light] {
                    layer.cornerRadius = Self.cornerRadius * look.scale
                    layer.cornerCurve = .continuous
                }
            }
        }
    }

    private func fill() {
        let size = CGSize(width: bounds.width / look.scale, height: bounds.height / look.scale)
        let added = StartupWave.squares(covering: size).filter { tiles[$0.position] == nil }.map { Tile(square: $0) }
        guard !added.isEmpty else { return }
        for tile in added {
            tile.base.opacity = Float(tile.square.strength)
            tile.light.opacity = 0
            tile.logo.opacity = Self.logoStrength
            tile.logo.contentsGravity = .resizeAspect
            tile.base.addSublayer(tile.light)
            if tile.square.logo != nil { tile.base.addSublayer(tile.logo) }
            grid.addSublayer(tile.base)
            tiles[tile.square.position] = tile
            animate(tile)
        }
        paint()
    }

    private func paint() {
        let contentsScale = window?.backingScaleFactor ?? 2
        let logos = Dictionary(uniqueKeysWithValues: HomeSquares.logos.map { ($0, logoImage(for: $0)) })
        withoutImplicitAnimations {
            for tile in tiles.values {
                tile.base.backgroundColor = look.square.cgColor
                tile.light.backgroundColor = look.light.cgColor
                guard let logo = tile.square.logo else { continue }
                tile.logo.contentsScale = contentsScale
                tile.logo.contents = logos[logo]??.layerContents(forContentsScale: contentsScale)
            }
        }
    }

    private func logoImage(for agent: String) -> NSImage? {
        guard let asset = AgentLogo.asset(for: agent, isLight: look.theme.isLight),
              let source = NSImage(named: asset.name) else { return nil }
        let side = HomeSquares.logoSide * look.scale
        let ratio = side / max(source.size.width, source.size.height, 1)
        let size = NSSize(width: source.size.width * ratio, height: source.size.height * ratio)
        let tint = look.theme.nsColor(.fg)
        return NSImage(size: size, flipped: false) { frame in
            source.draw(in: frame)
            if asset.template {
                tint.set()
                frame.fill(using: .sourceAtop)
            }
            return true
        }
    }

    private func enter() {
        guard isWaiting() else { return }
        withoutImplicitAnimations { grid.isHidden = false }
        guard !look.isStill else { return }
        let entrance = CABasicAnimation(keyPath: "opacity")
        entrance.fromValue = 0
        entrance.duration = Self.entranceDuration
        grid.add(entrance, forKey: "entrance")
    }

    private func animate() {
        for tile in tiles.values { animate(tile) }
    }

    private func animate(_ tile: Tile) {
        for layer in [tile.base, tile.light, tile.logo] { layer.removeAllAnimations() }
        guard !look.isStill, window != nil else { return }
        let begin = start + tile.square.delay
        let strength = tile.square.strength
        let logoStrength = Double(Self.logoStrength)
        let shown = [0, 0.12, 0.48, 0.78, 1]
        let drawn = [0, 0.1, 0.28, 1]
        tile.base.add(wave("opacity", [0, strength, strength, 0, 0], at: shown, begin: begin), forKey: "opacity")
        tile.base.add(wave("transform.scale", [0.6, 1, 1, 0.92, 0.92], at: shown, begin: begin), forKey: "scale")
        tile.light.add(wave("opacity", [1, 1, 0, 0], at: [0, 0.08, 0.3, 1], begin: begin), forKey: "opacity")
        guard tile.square.logo != nil else { return }
        tile.logo.add(wave("opacity", [0, 0, logoStrength, logoStrength], at: drawn, begin: begin), forKey: "opacity")
        tile.logo.add(wave("transform.scale", [0.5, 0.5, 1, 1], at: drawn, begin: begin), forKey: "scale")
    }

    private func wave(_ keyPath: String, _ values: [Double], at times: [Double],
                      begin: CFTimeInterval) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.setValue(times, forKey: "keyTimes")
        animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeOut), count: values.count - 1)
        animation.beginTime = begin
        animation.duration = StartupWave.cycle
        animation.repeatCount = .infinity
        animation.fillMode = .backwards
        return animation
    }

    private func withoutImplicitAnimations(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}
