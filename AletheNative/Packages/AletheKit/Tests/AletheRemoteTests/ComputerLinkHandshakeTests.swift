@testable import AletheRemote
import CryptoKit
import Foundation
import Testing

@Suite struct ComputerLinkHandshakeTests {
    @Test func matchesTheClickLinkContractVector() throws {
        let privateBytes = stride(from: 0, to: 64, by: 2).compactMap { offset -> UInt8? in
            let text = "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ac177fba51db92c2a"
            let start = text.index(text.startIndex, offsetBy: offset)
            return UInt8(text[start..<text.index(start, offsetBy: 2)], radix: 16)
        }
        let key = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data(privateBytes))
        let asks = ComputerLinkHandshake.Side(
            machineID: "asks-machine", name: "Laptop", platform: "macos",
            key: key.publicKey.rawRepresentation, nonce: Data(repeating: 1, count: 32)
        )
        let answers = ComputerLinkHandshake.Side(
            machineID: "answers-machine", name: "Escritório", platform: "windows",
            key: try #require(Data(base64Encoded: "3p7bfXt9wbTTW2HC7OQ1Nz+DQ8hbeGdNrfx+FG+IK08=")),
            nonce: Data(repeating: 2, count: 32)
        )
        #expect(asks.commitment.base64EncodedString() == "rpxXlK3fkf7+2wg9oGLa2sSbdniSErFd067vb8qZ3dY=")
        let agreed = try ComputerLinkHandshake.agree(privateKey: key, asks: asks, answers: answers, role: .asks)
        #expect(agreed.code == "089526")
        #expect(agreed.secret == "KxbwG9HQYHhLZRNQuFmuHqRDV2FTB0o5oa0zDOcrCWI")
    }

    @Test func bothComputersDeriveTheSameCodeAndSecret() throws {
        let first = Curve25519.KeyAgreement.PrivateKey()
        let second = Curve25519.KeyAgreement.PrivateKey()
        let asks = ComputerLinkHandshake.Side(
            machineID: "first", name: "Laptop", platform: "macos",
            key: first.publicKey.rawRepresentation, nonce: Data(repeating: 1, count: 32)
        )
        let answers = ComputerLinkHandshake.Side(
            machineID: "second", name: "Desktop", platform: "linux",
            key: second.publicKey.rawRepresentation, nonce: Data(repeating: 2, count: 32)
        )
        let outgoing = try ComputerLinkHandshake.agree(
            privateKey: first, asks: asks, answers: answers, role: .asks
        )
        let incoming = try ComputerLinkHandshake.agree(
            privateKey: second, asks: asks, answers: answers, role: .answers
        )
        #expect(outgoing.code == incoming.code)
        #expect(outgoing.secret == incoming.secret)
        #expect(outgoing.code.count == 6)
        #expect(outgoing.secret.count == 43)
    }

    @Test func refusesMalformedPublicValues() {
        let invalid = ComputerLinkHandshake.Side(
            machineID: "peer", name: "Peer", platform: "macos", key: Data(), nonce: Data()
        )
        #expect(throws: (any Error).self) {
            try ComputerLinkHandshake.agree(
                privateKey: Curve25519.KeyAgreement.PrivateKey(), asks: invalid, answers: invalid, role: .asks
            )
        }
    }
}
