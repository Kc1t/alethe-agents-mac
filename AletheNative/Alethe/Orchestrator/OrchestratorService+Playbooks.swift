import AletheIntegrations
import AletheOrchestrator
import Foundation

enum PlaybooksReading {
    static let recheck = Duration.seconds(30)

    static func text(_ file: PlaybooksFile = .standard()) async -> String? {
        await Task.detached(priority: .utility) { () -> String? in try? file.read().text }.value
    }

    static func document(_ text: String) async -> OrderedJSON {
        await Task.detached(priority: .utility) { () -> OrderedJSON in (try? PlaybooksYAML.parse(text)) ?? .null }.value
    }
}

extension OrchestratorService {
    func syncPlaybooks() async {
        guard let preparing, let core = await preparing.value, let text = await PlaybooksReading.text() else {
            return
        }
        await core.setPlaybooks(await PlaybooksReading.document(text))
    }

    func watchPlaybooks(_ core: OrchestratorCore) {
        playbooksWatch?.cancel()
        playbooksWatch = Task {
            var pushed: String?
            while !Task.isCancelled {
                if let text = await PlaybooksReading.text(), text != pushed {
                    await core.setPlaybooks(await PlaybooksReading.document(text))
                    pushed = text
                }
                try? await Task.sleep(for: PlaybooksReading.recheck)
            }
        }
    }
}
