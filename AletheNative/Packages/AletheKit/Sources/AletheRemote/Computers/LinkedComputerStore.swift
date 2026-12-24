import Foundation
import Synchronization

public final class LinkedComputerStore: Sendable {
    public static let fileName = "computers.json"
    static let limit = 8
    static let machineIDLength = 32

    private let file: URL
    private let state: Mutex<LinkedComputersFile>

    public init(folder: URL) {
        file = folder.appending(path: Self.fileName)
        state = Mutex(Self.load(file) ?? LinkedComputersFile(
            machineId: RemoteText.randomToken(length: Self.machineIDLength), computers: []
        ))
    }

    public var computers: [LinkedComputer] { state.withLock { $0.computers } }
    var machineID: String { state.withLock { $0.machineId } }

    public func computer(_ reference: String) -> LinkedComputer? {
        let all = computers
        return all.first { $0.id == reference }
            ?? all.first { $0.name.caseInsensitiveCompare(reference) == .orderedSame }
    }

    func add(_ computer: LinkedComputer) throws(ComputerLinkError) {
        try change { file throws(ComputerLinkError) in
            var others = file.computers.filter { $0.machineId != computer.machineId }
            guard others.count < Self.limit else {
                throw ComputerLinkError(.limitReached, "at most \(Self.limit) computers can be linked")
            }
            var persisted = computer
            persisted.linkedAt = Date(timeIntervalSince1970: computer.linkedAt.timeIntervalSince1970.rounded(.down))
            others.append(persisted)
            file.computers = others
        }
    }

    public func remove(_ id: String) {
        try? change { $0.computers.removeAll { $0.id == id } }
    }

    func move(_ id: String, to url: String) {
        guard computer(id)?.url != url else { return }
        try? change { file in
            guard let index = file.computers.firstIndex(where: { $0.id == id }) else { return }
            file.computers[index].url = url
        }
    }

    private func change(
        _ body: (inout LinkedComputersFile) throws(ComputerLinkError) -> Void
    ) throws(ComputerLinkError) {
        let result = state.withLock { current -> Result<Void, ComputerLinkError> in
            var next = current
            do throws(ComputerLinkError) {
                try body(&next)
                try save(next)
            } catch {
                return .failure(error)
            }
            current = next
            return .success(())
        }
        try result.get()
    }

    private func save(_ content: LinkedComputersFile) throws(ComputerLinkError) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manager = FileManager.default
        let staged = file.appendingPathExtension("new")
        do {
            let data = try encoder.encode(content)
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? manager.removeItem(at: staged)
            guard manager.createFile(atPath: staged.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            guard rename(staged.path, file.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
        } catch {
            throw ComputerLinkError(.refused, "the linked computers could not be saved")
        }
    }

    private static func load(_ file: URL) -> LinkedComputersFile? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let content = try? decoder.decode(LinkedComputersFile.self, from: data) { return content }
        try? FileManager.default.moveItem(at: file, to: file.appendingPathExtension("unreadable"))
        return nil
    }
}
