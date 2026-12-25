import CryptoKit
import Foundation

struct ComputerDeskIncoming {
    enum Stage { case committed, shown, accepted, refused, linked(String) }
    let id: String
    let address: String
    let caller: ComputerDeskWire.Caller
    let started: Date
    let commitment: Data
    var privateKey: Curve25519.KeyAgreement.PrivateKey?
    let own: ComputerLinkHandshake.Side
    var agreement: ComputerLinkHandshake.Agreement?
    var stage = Stage.committed

    func isOver(at now: Date) -> Bool {
        let limit = privateKey == nil ? ComputerDeskWire.lifetime : ComputerDeskWire.showTime
        return now.timeIntervalSince(started) >= limit
    }

    func isOpen(at now: Date) -> Bool {
        guard !isOver(at: now) else { return false }
        if case .refused = stage { return false }
        if case .linked = stage { return false }
        return true
    }
}
