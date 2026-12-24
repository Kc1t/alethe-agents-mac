import AletheDesign
import AletheOrchestrator
import AletheRemote
import Foundation

extension String {
    static func computerText(_ key: String, name: String = "") -> String {
        String(localized: String.LocalizationValue(key)).replacingOccurrences(of: "{name}", with: name)
    }
}

enum ComputersText {
    private static let platforms = ["macos": "macOS", "windows": "Windows", "linux": "Linux"]

    static func platform(_ value: String) -> String { platforms[value] ?? value }

    static func error(_ error: ComputerLinkError) -> String {
        let known: [ComputerLinkError.Reason: String.LocalizationValue] = [
            .invalidLink: "computers.errorInvalid", .expiredLink: "computers.errorExpired",
            .unsupported: "computers.errorUnsupported", .unreachable: "computers.errorUnreachable",
            .unanswered: "computers.errorUnreachable", .ownLink: "computers.errorOwn",
            .limitReached: "computers.errorLimit", .busy: "computers.errorBusy", .refused: "computers.errorRefused",
        ]
        return known[error.reason].map { String(localized: $0) } ?? error.message
    }

    static func status(_ status: LinkedComputerStatus?) -> String {
        guard let status else { return .computerText("computers.checking") }
        if status.problem != nil { return .computerText("computers.refusedState") }
        guard status.isOnline else { return .computerText("computers.offline") }
        return .computerText(status.allowsControl == true ? "computers.online" : "computers.notAllowed")
    }

    static func tone(_ status: LinkedComputerStatus?) -> ComputerDeskBoard.Tone {
        guard let status else { return .off }
        if status.problem != nil { return .attention }
        guard status.isOnline else { return .off }
        return status.allowsControl == true ? .online : .attention
    }

    static func hint(_ status: LinkedComputerStatus?) -> String {
        guard let status else { return .computerText("computers.checking") }
        if let problem = status.problem {
            return .computerText("computers.refusedHint") + " " + problem
        }
        if !status.isOnline { return .computerText("computers.offlineHint") }
        return status.allowsControl == true ? "" : .computerText("computers.notAllowedHint")
    }

    static func outcome(_ request: ComputerLinkRequest) -> String {
        if request.progress == .linked { return .computerText("computers.linked", name: request.name) }
        if request.progress == .refused { return .computerText("computers.refused", name: request.name) }
        if request.progress == .expired { return .computerText("computers.expired") }
        if case .failed(let error) = request.progress { return Self.error(error) }
        return .computerText("computers.waiting", name: request.name)
    }
}
