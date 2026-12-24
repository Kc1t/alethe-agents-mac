import CryptoKit
import Foundation

enum ComputerDeskWire {
    static let version: UInt32 = 1
    static let ask = "/api/computers/link/ask"
    static let show = "/api/computers/link/show"
    static let result = "/api/computers/link/result"
    static let prefix = "/api/computers/"
    static let lifetime: TimeInterval = 120
    static let showTime: TimeInterval = 10
    static let rateWindow: TimeInterval = 300
    static let requestsPerWindow = 6
    static let maximumFound = 24
    static let textBytes = 256
    static let ports: ClosedRange<UInt16> = 9361...9380
    static let pollInterval: Duration = .seconds(1)
    static let repeatSeconds: TimeInterval = 5
    static let stepTimeout: TimeInterval = 6
    static let over = "That link request is over"
    static let off = "linked computers are turned off there"
    static let service = "_alethe._tcp"

    struct Caller: Codable, Sendable {
        let machineId: String
        let name: String
        let platform: String

        var plausible: Bool {
            !machineId.isEmpty && [machineId, name, platform].allSatisfy { $0.utf8.count <= textBytes }
        }

        func side(key: Data, nonce: Data) -> ComputerLinkHandshake.Side {
            ComputerLinkHandshake.Side(machineID: machineId, name: name, platform: platform, key: key, nonce: nonce)
        }
    }

    struct Ask: Codable { let version: UInt32; let computer: Caller; let commitment: String }
    struct AskReply: Codable { let request: String; let computer: Caller; let key: String; let nonce: String }
    struct Show: Codable { let request: String; let key: String; let nonce: String }
    struct ResultBody: Codable { let request: String; let box: String }
    enum Says: String { case wait, same, cancel }
    enum Outcome: String { case waiting, accepted, refused, linked }

    static func value(_ text: String) -> Data? {
        guard let data = Data(base64Encoded: text), data.count == ComputerLinkHandshake.valueBytes else { return nil }
        return data
    }

    static func nonce() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    static func fallbackURL(_ address: String) -> String {
        let host = address.contains(":") ? "[\(address)]" : address
        return "http://\(host):\(RemoteLimits.httpPorts.lowerBound)"
    }
}
