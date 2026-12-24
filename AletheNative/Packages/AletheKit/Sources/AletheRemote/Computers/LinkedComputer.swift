import Foundation

public struct ComputerIdentity: Hashable, Sendable {
    public static let platform = "macos"
    public static let systemName = "macOS"

    public var name: String
    public var platform: String

    public init(name: String, platform: String = Self.platform) {
        let cleaned = RemoteText.sanitize(name).trimmingCharacters(in: .whitespaces)
        self.name = RemoteText.truncated(cleaned.isEmpty ? "Computer" : cleaned, to: RemoteLimits.maxDeviceName)
        self.platform = platform
    }

    public func resolvingLocalName(systemName: String = Self.systemName) -> ComputerIdentity {
        ComputerIdentity(name: Self.displayName(name, systemName: systemName), platform: platform)
    }

    static func displayName(_ name: String, systemName: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if RemoteHost.normalizedIP(trimmed) != nil || trimmed.lowercased().hasPrefix("localhost") { return systemName }
        return name
    }
}

public struct LinkedComputer: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var machineId: String
    public var name: String
    public var platform: String
    public var url: String?
    public var linkedAt: Date
    var secret: String
}

struct LinkedComputersFile: Codable, Equatable {
    var machineId: String
    var computers: [LinkedComputer]
}

public struct ComputerLinkError: Error, Equatable, Sendable, LocalizedError {
    public enum Reason: Sendable {
        case invalidLink, expiredLink, ownLink, limitReached, busy, unsupported, unreachable, unanswered, refused
    }

    public var reason: Reason
    public var message: String

    public init(_ reason: Reason, _ message: String) {
        self.reason = reason
        self.message = message
    }

    public var errorDescription: String? { message }
    public var isSilence: Bool { [.unreachable, .unanswered].contains(reason) }
}
