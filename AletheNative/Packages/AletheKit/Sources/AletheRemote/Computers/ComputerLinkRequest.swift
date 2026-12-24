import Foundation

public struct ComputerLinkRequest: Equatable, Sendable {
    public enum Progress: Equatable, Sendable {
        case comparing, waiting, linked, refused, expired, failed(ComputerLinkError)
    }

    public let id: String
    public let name: String
    public let platform: String
    public let code: String
    public let expiresAt: Date
    public internal(set) var progress: Progress
}
