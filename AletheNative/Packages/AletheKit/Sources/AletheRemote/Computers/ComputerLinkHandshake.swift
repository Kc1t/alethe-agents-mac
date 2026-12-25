import CryptoKit
import Foundation

struct ComputerLinkHandshake {
    enum Role { case asks, answers }
    enum Failure: Error { case invalidValue, mismatchedKey }

    struct Side {
        let machineID: String
        let name: String
        let platform: String
        let key: Data
        let nonce: Data

        var commitment: Data {
            Data(SHA256.hash(data: Data("alethe-link/1 commit".utf8) + key + nonce))
        }

        var parts: [Data] {
            [Data(machineID.utf8), Data(name.utf8), Data(platform.utf8), key, nonce]
        }

        var hasValidValues: Bool { key.count == valueBytes && nonce.count == valueBytes }
    }

    struct Agreement {
        let code: String
        let secret: String
    }

    static let valueBytes = 32
    private static let codeCount: UInt64 = 1_000_000

    static func agree(
        privateKey: Curve25519.KeyAgreement.PrivateKey, asks: Side, answers: Side, role: Role
    ) throws -> Agreement {
        guard asks.hasValidValues, answers.hasValidValues else { throw Failure.invalidValue }
        let own = role == .asks ? asks : answers
        let peer = role == .asks ? answers : asks
        guard privateKey.publicKey.rawRepresentation == own.key else { throw Failure.mismatchedKey }
        let publicKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peer.key)
        let shared = try privateKey.sharedSecretFromKeyAgreement(with: publicKey)
        guard shared.withUnsafeBytes({ $0.contains { $0 != 0 } }) else { throw Failure.invalidValue }
        let transcript = transcript(asks: asks, answers: answers)
        let digest = SHA256.hash(data: Data("alethe-link/1 code".utf8) + transcript)
        let number = digest.prefix(8).reduce(UInt64.zero) { ($0 << 8) | UInt64($1) } % codeCount
        let secret = shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: transcript,
            sharedInfo: Data("alethe-link/1 secret".utf8), outputByteCount: valueBytes
        )
        let encoded = secret.withUnsafeBytes { Data($0).base64EncodedString() }
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return Agreement(code: String(format: "%06llu", number), secret: encoded)
    }

    static func transcript(asks: Side, answers: Side) -> Data {
        let parts = [Data("alethe-link/1 transcript".utf8)] + asks.parts + answers.parts
        var digest = SHA256()
        for part in parts {
            var length = UInt32(part.count).bigEndian
            withUnsafeBytes(of: &length) { digest.update(data: Data($0)) }
            digest.update(data: part)
        }
        return Data(digest.finalize())
    }
}
