@testable import AletheTerminal
import Darwin
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1))) struct PTYLargePasteTests {
    private static let pasteSize = 1 << 20
    private static let lastLine = 200_000
    private static let patience: Duration = .seconds(20)

    @Test func pastingIntoAChildThatIsNotReadingKeepsTheOutputFlowing() async throws {
        let script = "stty raw -echo; echo ready; seq 1 \(Self.lastLine); "
            + "head -c \(Self.pasteSize) > /dev/null; echo pasted"
        let process = try PTYProcess(PTYLaunch(
            executable: "/bin/sh",
            arguments: ["sh", "-c", script],
            environment: ["PATH": "/usr/bin:/bin"],
            workingDirectory: nil,
            size: PTYSize(columns: 80, rows: 24)
        ))
        let paste = Data(repeating: UInt8(ascii: "x"), count: Self.pasteSize)
        let watch = StreamWatch(markers: ["ready", "\n\(Self.lastLine)", "pasted"])
        let code: Int32? = await withCheckedContinuation { continuation in
            let finish = ExitOrDeadline(continuation)
            process.onOutput = { chunk in
                if watch.record(chunk).contains("ready") { process.write(paste) }
            }
            process.onExit = { finish.resume($0) }
            process.start()
            Task {
                try? await Task.sleep(for: Self.patience)
                finish.resume(nil)
            }
        }
        if code == nil { kill(-process.pid, SIGKILL) }
        #expect(code == 0)
        #expect(watch.seen.contains("\n\(Self.lastLine)"))
        #expect(watch.seen.contains("pasted"))
    }
}

private final class ExitOrDeadline: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Int32?, Never>?

    init(_ continuation: CheckedContinuation<Int32?, Never>) {
        self.continuation = continuation
    }

    func resume(_ code: Int32?) {
        let waiting = lock.withLock {
            let waiting = continuation
            continuation = nil
            return waiting
        }
        waiting?.resume(returning: code)
    }
}

private final class StreamWatch: @unchecked Sendable {
    private static let window = 32
    private let lock = NSLock()
    private let markers: [String]
    private var tail = Data()
    private var found: Set<String> = []

    init(markers: [String]) {
        self.markers = markers
    }

    var seen: Set<String> { lock.withLock { found } }

    func record(_ chunk: Data) -> Set<String> {
        lock.withLock {
            let text = String(bytes: tail + chunk, encoding: .utf8) ?? ""
            tail = (tail + chunk).suffix(Self.window)
            let fresh = Set(markers.filter { !found.contains($0) && text.contains($0) })
            found.formUnion(fresh)
            return fresh
        }
    }
}
