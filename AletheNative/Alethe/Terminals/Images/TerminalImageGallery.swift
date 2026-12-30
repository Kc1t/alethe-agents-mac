import AletheAgents
import AletheModel
import AletheTerminal
import AppKit

@MainActor @Observable
final class TerminalImageGallery {
    let images: [TerminalImage]
    let project: ProjectID
    private(set) var index: Int
    private(set) var originals: [UInt32: Data] = [:]
    private var finished: Set<UInt32> = []
    @ObservationIgnored private let sessionID: String?
    @ObservationIgnored private var searches: [UInt32: Task<Data, Never>] = [:]

    init(hit: TerminalImageHit, project: ProjectID, sessionID: String?) {
        images = hit.images
        index = hit.index
        self.project = project
        self.sessionID = sessionID
        startSearch()
    }

    var current: TerminalImage { images[index] }
    var shown: Data { originals[current.id] ?? current.png }
    var isSearching: Bool { !finished.contains(current.id) }

    func move(_ delta: Int) {
        guard images.count > 1 else { return }
        index = (index + delta + images.count) % images.count
        startSearch()
    }

    func best() async -> Data {
        await startSearch().value
    }

    @discardableResult
    private func startSearch() -> Task<Data, Never> {
        let image = current
        if let search = searches[image.id] { return search }
        let sessionID = sessionID
        let search = Task {
            let found = await Task.detached(priority: .userInitiated) {
                Self.original(of: image.png, sessionID: sessionID)
            }.value
            if let found { originals[image.id] = found }
            finished.insert(image.id)
            return found ?? image.png
        }
        searches[image.id] = search
        return search
    }

    nonisolated private static func original(of thumbnail: Data, sessionID: String?) -> Data? {
        guard let sessionID, let transcript = TranscriptImages.transcript(sessionID: sessionID),
              var search = OriginalImageSearch(thumbnail: thumbnail) else { return nil }
        TranscriptImages.newestFirst(in: transcript) { search.shouldContinue(after: $0) }
        return search.original
    }
}
