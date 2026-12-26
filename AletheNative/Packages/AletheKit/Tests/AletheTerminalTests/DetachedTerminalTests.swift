import AletheDesign
@testable import AletheTerminal
import AppKit
import Foundation
import Testing

@MainActor
@Suite(.serialized) struct DetachedTerminalTests {
    private static let titles = 1_000
    private static let outputBytes = 50 << 20
    private static let memoryAllowanceMB = 40.0
    private static let patience: TimeInterval = 300
    private static let script = "read go; i=0; while [ $i -lt \(titles) ]; do printf '\\033]0;title-%d\\007' $i; "
        + "i=$((i+1)); done; yes 0123456789abcdefghijklmnopqrstuvwxyz | head -c \(outputBytes); echo finished"

    @Test func aDetachedTerminalKeepsProcessingWithBoundedMemory() throws {
        let pane = try TerminalPaneView(
            launch: PTYLaunch(executable: "/bin/sh", arguments: ["sh", "-c", Self.script],
                              environment: ["PATH": "/usr/bin:/bin"], workingDirectory: nil,
                              size: PTYSize(columns: 80, rows: 24)),
            theme: ThemeCatalog.builtin.defaultTheme)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        let host = NSView(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        window.contentView = host
        host.addSubview(pane)
        pane.frame = host.bounds
        window.orderBack(nil)
        defer { window.close() }
        let output = OutputWatch()
        _ = pane.tap.observeOutput { output.record($0) }
        pump(1.5)
        pane.removeFromSuperview()
        pump(0.2)
        let baseline = SystemResources.footprintMB(of: getpid())
        var peak = baseline
        pane.type("go\n")
        let deadline = Date().addingTimeInterval(Self.patience)
        while !output.finished, Date() < deadline {
            pump(0.1)
            peak = max(peak, SystemResources.footprintMB(of: getpid()))
        }
        pane.terminate()
        #expect(output.finished, "read \(output.byteCount) bytes")
        #expect(peak - baseline < Self.memoryAllowanceMB, "memory grew by \(peak - baseline) MB")
    }

    private func pump(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    }
}

private final class OutputWatch: @unchecked Sendable {
    private static let marker = Data("finished".utf8)
    private let lock = NSLock()
    private var tail = Data()
    private var bytes = 0
    private var done = false

    var finished: Bool { lock.withLock { done } }
    var byteCount: Int { lock.withLock { bytes } }

    func record(_ chunk: Data) {
        lock.withLock {
            bytes += chunk.count
            let window = tail + chunk
            done = done || window.firstRange(of: Self.marker) != nil
            tail = window.suffix(Self.marker.count)
        }
    }
}
