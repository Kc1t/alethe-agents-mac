import Foundation
import Synchronization

public final class TranscriptTally<State: Sendable>: Sendable {
    private struct Entry: Sendable {
        var offset: UInt64
        var file: Int?
        var state: State
        var used: UInt64
    }

    private struct Store: Sendable {
        var entries: [String: Entry] = [:]
        var clock: UInt64 = 0
        var bytesRead: UInt64 = 0
    }

    private struct Reading {
        var bytes: UInt64 = 0
        var unfinished: Data?
        var exists = true
    }

    private static var chunkSize: Int { 256 * 1024 }

    private let initial: State
    private let capacity: Int
    private let store = Mutex(Store())

    public init(initial: State, capacity: Int = 256) {
        self.initial = initial
        self.capacity = max(1, capacity)
    }

    public var bytesRead: UInt64 { store.withLock { $0.bytesRead } }

    public func state(atPath path: String, apply: (inout State, Data) -> Bool) -> State {
        let cached = store.withLock { $0.entries.removeValue(forKey: path) }
        var entry = cached ?? Entry(offset: 0, file: nil, state: initial, used: 0)
        let reading = readAppended(atPath: path, into: &entry, apply: apply)
        store.withLock { store in
            store.clock += 1
            store.bytesRead += reading.bytes
            entry.used = store.clock
            guard reading.exists else { return }
            if store.entries[path] == nil, store.entries.count >= capacity,
               let oldest = store.entries.min(by: { $0.value.used < $1.value.used }) {
                store.entries.removeValue(forKey: oldest.key)
            }
            store.entries[path] = entry
        }
        guard let unfinished = reading.unfinished else { return entry.state }
        var result = entry.state
        _ = apply(&result, unfinished)
        return result
    }

    private func readAppended(atPath path: String, into entry: inout Entry,
                              apply: (inout State, Data) -> Bool) -> Reading {
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        let file = attributes?[.systemFileNumber] as? Int
        let size = attributes?[.size] as? UInt64 ?? 0
        if attributes == nil || size < entry.offset || file != entry.file {
            entry = Entry(offset: 0, file: file, state: initial, used: entry.used)
        }
        guard attributes != nil else { return Reading(exists: false) }
        guard size > entry.offset, let handle = FileHandle(forReadingAtPath: path) else { return Reading() }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: entry.offset)) != nil else { return Reading() }
        var read: UInt64 = 0
        var base = entry.offset
        var pending = Data()
        var oversized = false
        while let chunk = try? handle.read(upToCount: Self.chunkSize), !chunk.isEmpty {
            read += UInt64(chunk.count)
            var start = chunk.startIndex
            while let newline = chunk[start...].firstIndex(of: UInt8(ascii: "\n")) {
                pending.append(oversized ? Data() : chunk[start..<newline])
                let keepsGoing = oversized || pending.count > JSONLReader.maxLineBytes || pending.isEmpty
                    || apply(&entry.state, pending)
                entry.offset = base + UInt64(chunk.distance(from: chunk.startIndex, to: newline) + 1)
                guard keepsGoing else { return Reading(bytes: read) }
                pending.removeAll(keepingCapacity: true)
                oversized = false
                start = chunk.index(after: newline)
            }
            pending.append(oversized ? Data() : chunk[start...])
            if pending.count > JSONLReader.maxLineBytes {
                oversized = true
                pending.removeAll()
            }
            base += UInt64(chunk.count)
        }
        return Reading(bytes: read, unfinished: oversized || pending.isEmpty ? nil : pending)
    }
}
