import Darwin
import Foundation

final class PTYInputWriter {
    private let makeWritableSource: (Int32) -> DispatchSourceWrite
    private var pending = PTYPendingInput()
    private var writableSource: DispatchSourceWrite?
    private var descriptor: Int32 = -1

    init(makeWritableSource: @escaping (Int32) -> DispatchSourceWrite) {
        self.makeWritableSource = makeWritableSource
    }

    func write(_ data: Data, to descriptor: Int32) {
        guard descriptor >= 0 else { return }
        self.descriptor = descriptor
        pending.append(data)
        guard writableSource == nil else { return }
        flush()
    }

    func stop() {
        writableSource?.cancel()
        writableSource = nil
        pending.removeAll()
    }

    private func flush() {
        let descriptor = descriptor
        let outcome = pending.flush { Self.write($0, to: descriptor) }
        guard outcome != .blocked else {
            waitUntilWritable()
            return
        }
        writableSource?.cancel()
        writableSource = nil
        if outcome == .failed { pending.removeAll() }
    }

    private func waitUntilWritable() {
        guard writableSource == nil else { return }
        let source = makeWritableSource(descriptor)
        source.setEventHandler { [weak self] in self?.flush() }
        source.resume()
        writableSource = source
    }

    private static func write(_ bytes: UnsafeRawBufferPointer, to descriptor: Int32) -> PTYPendingInput.Attempt {
        guard let base = bytes.baseAddress, !bytes.isEmpty else { return .wrote(0) }
        while true {
            let written = Darwin.write(descriptor, base, bytes.count)
            if written >= 0 { return .wrote(written) }
            guard errno == EINTR else { return errno == EAGAIN ? .wouldBlock : .failed }
        }
    }
}
