import AletheIntegrations
import CryptoKit
import Foundation

struct ComputerLinkBox {
    enum Purpose: String { case pair, call, link }
    enum Direction: String { case request, reply }

    private static let version = "alethe-link/1"
    private static let keyLength = 32

    let secret: String
    let purpose: Purpose

    func seal(_ object: OrderedJSONObject, _ direction: Direction) throws -> String {
        try seal(Data(OrderedJSON.object(object).compactRendered().utf8), direction, nonce: ChaChaPoly.Nonce())
    }

    func seal(_ data: Data, _ direction: Direction, nonce: ChaChaPoly.Nonce) throws -> String {
        let sealed = try ChaChaPoly.seal(data, using: key, nonce: nonce, authenticating: label(direction))
        return sealed.combined.base64EncodedString()
    }

    func open(_ box: String, _ direction: Direction) -> OrderedJSONObject? {
        guard let data = Data(base64Encoded: box), let sealed = try? ChaChaPoly.SealedBox(combined: data),
              let opened = try? ChaChaPoly.open(sealed, using: key, authenticating: label(direction))
        else { return nil }
        return try? OrderedJSON.parse(opened).objectValue
    }

    private var key: SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data(secret.utf8)),
                               info: Data("\(Self.version) \(purpose.rawValue)".utf8), outputByteCount: Self.keyLength)
    }

    private func label(_ direction: Direction) -> Data {
        Data("\(Self.version) \(purpose.rawValue) \(direction.rawValue)".utf8)
    }
}
