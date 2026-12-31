import AletheDesign
import AletheModel
import AppKit
import SwiftUI

struct HomeCharacter: NSViewRepresentable {
    let mood: HomeMood
    let news: Bool
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var metrics

    func makeNSView(context: Context) -> HomeCharacterCanvas { HomeCharacterCanvas(frame: .zero) }

    func updateNSView(_ view: HomeCharacterCanvas, context: Context) {
        view.mood = mood
        view.news = news
        view.foreground = NSColor(theme[.fg])
        view.configure(outline: theme.isLight ? PixelArtInk.outlineOnLight : NSColor(theme[.bg]),
                       reducedMotion: metrics.reducesMotion)
    }
}

final class HomeCharacterCanvas: NSView {
    private struct Poses: Decodable {
        let ink: [String: String]
        let width: Int

        enum CodingKeys: String, CodingKey {
            case ink, seat, clips
            case width = "w"
        }
        let seat: Int
        let clips: [String: [String]]
    }

    private static let gridSide = 30
    private static let interval = 1.0 / 9.0
    private static let poses: Poses? = {
        guard let url = Bundle.main.url(forResource: "alethe", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Poses.self, from: data)
    }()
    var mood: HomeMood = .wave
    var news = false
    var foreground = NSColor.labelColor
    private var images: [String: [NSImage]] = [:]
    private var timer: Timer?
    private var tick = 0
    private var reducedMotion = false
    private var outline: NSColor?

    override init(frame: NSRect) {
        super.init(frame: frame)
        NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
                                               name: NSWindow.didMiniaturizeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
                                               name: NSWindow.didDeminiaturizeNotification, object: nil)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("HomeCharacterCanvas is created in code") }

    func configure(outline: NSColor, reducedMotion: Bool) {
        if self.outline != outline {
            self.outline = outline
            images = Self.poses?.clips.mapValues { $0.map { render($0, outline: outline) } } ?? [:]
        }
        self.reducedMotion = reducedMotion
        visibilityChanged()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibilityChanged()
    }

    override func viewDidHide() { super.viewDidHide(); visibilityChanged() }
    override func viewDidUnhide() { super.viewDidUnhide(); visibilityChanged() }

    @objc private func visibilityChanged() {
        let shown = window.map { !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
        guard !reducedMotion, shown, !isHiddenOrHasHiddenAncestor else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.tick += 1
                self.needsDisplay = true
            }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let activeMood = mood
        let restingPose = reducedMotion || tick % 190 < 26 ? "wave" : tick % 38 < 2 ? "blink" : "sit"
        let pose = activeMood == .wave ? restingPose : activeMood.rawValue
        guard let frames = images[pose], !frames.isEmpty else { return }
        let divisor = pose == "sleep" ? 15 : pose == "sit" ? 3 : 1
        let image = frames[reducedMotion ? 0 : (tick / divisor) % frames.count]
        NSGraphicsContext.current?.imageInterpolation = .none
        image.draw(in: bounds)
        if news { drawNews() }
        if activeMood == .sleep { drawSleep() }
    }

    private func drawSleep() {
        let unit = bounds.width / CGFloat(Self.gridSide)
        let glyph = ["###", "  #", " # ", "#  ", "###"]
        for index in 0..<3 {
            let progress = reducedMotion ? Double(index) / 3 : (Double(tick) / 34 + Double(index) / 3)
                .truncatingRemainder(dividingBy: 1)
            foreground.withAlphaComponent(min(1, progress * 6, (1 - progress) * 3)).setFill()
            let origin = CGPoint(x: 17 + (progress * 7).rounded(), y: 10 - (progress * 10).rounded())
            for (row, line) in glyph.enumerated() {
                for (column, character) in line.enumerated() where character == "#" {
                    let dot = CGRect(x: origin.x + Double(column), y: origin.y + Double(row), width: 1, height: 1)
                    fill(dot, unit: unit)
                }
            }
        }
    }

    private func drawNews() {
        let unit = bounds.width / CGFloat(Self.gridSide)
        foreground.setFill()
        for rect in [CGRect(x: 4, y: 2, width: 5, height: 8), CGRect(x: 3, y: 3, width: 7, height: 6),
                     CGRect(x: 9, y: 9, width: 2, height: 2)] { fill(rect, unit: unit) }
        outline?.setFill()
        fill(CGRect(x: 6, y: 3, width: 1, height: 3), unit: unit)
        fill(CGRect(x: 6, y: 7, width: 1, height: 1), unit: unit)
    }

    private func fill(_ rect: CGRect, unit: CGFloat) {
        CGRect(x: rect.minX * unit, y: (30 - rect.maxY) * unit,
               width: rect.width * unit, height: rect.height * unit).fill()
    }

    private func render(_ frame: String, outline: NSColor) -> NSImage {
        let side = Self.gridSide
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        for (row, line) in frame.split(separator: "/").enumerated() {
            for (column, character) in line.enumerated() where character != "." {
                let ink = Self.poses?.ink[String(character)].flatMap(PixelArtInk.color)
                (ink ?? outline).setFill()
                let x = 4 + (Self.poses?.width ?? 20) - 1 - column
                let y = side - 1 - (25 - (Self.poses?.seat ?? 15) + row)
                NSRect(x: x, y: y, width: 1, height: 1).fill()
            }
        }
        image.unlockFocus()
        return image
    }
}
