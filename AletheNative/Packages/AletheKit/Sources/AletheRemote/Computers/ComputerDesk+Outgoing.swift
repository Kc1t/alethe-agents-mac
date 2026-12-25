import AletheIntegrations
import CryptoKit
import Foundation

extension ComputerDesk {
    public func link(_ peer: NearbyComputer) async throws {
        try requireEnabled()
        guard peer.machineID != store.machineID else {
            throw ComputerLinkError(.ownLink, "That is this same computer")
        }
        guard hasRoom(for: peer.machineID) else {
            throw ComputerLinkError(.limitReached, "too many computers are linked here")
        }
        await cancelOutgoing()
        let token = UUID()
        generation = token
        let key = Curve25519.KeyAgreement.PrivateKey()
        let own = caller().side(key: key.publicKey.rawRepresentation, nonce: ComputerDeskWire.nonce())
        let ask = ComputerDeskWire.Ask(
            version: ComputerDeskWire.version, computer: caller(), commitment: own.commitment.base64EncodedString()
        )
        let data = try await client.linkStep(address: peer.address, path: ComputerDeskWire.ask, body: ask)
        try checkGeneration(token)
        guard let reply = try? JSONDecoder().decode(ComputerDeskWire.AskReply.self, from: data) else {
            throw ComputerLinkError(.unsupported, "an unknown answer")
        }
        guard reply.computer.plausible, reply.computer.machineId == peer.machineID else {
            throw ComputerLinkError(.refused, "another computer answered")
        }
        let agreement = try agreeOutgoing(key, own: own, reply: reply)
        let show = ComputerDeskWire.Show(
            request: reply.request, key: own.key.base64EncodedString(), nonce: own.nonce.base64EncodedString()
        )
        _ = try await client.linkStep(address: peer.address, path: ComputerDeskWire.show, body: show)
        try checkGeneration(token)
        beginOutgoing(reply, peer: peer, agreement: agreement)
    }

    func agreeOutgoing(
        _ key: Curve25519.KeyAgreement.PrivateKey, own: ComputerLinkHandshake.Side, reply: ComputerDeskWire.AskReply
    ) throws -> ComputerLinkHandshake.Agreement {
        guard let publicKey = ComputerDeskWire.value(reply.key), let nonce = ComputerDeskWire.value(reply.nonce),
              let agreed = try? ComputerLinkHandshake.agree(
                privateKey: key, asks: own, answers: reply.computer.side(key: publicKey, nonce: nonce), role: .asks
              ) else { throw ComputerLinkError(.refused, "the other computer sent an unusable key") }
        return agreed
    }

    func beginOutgoing(
        _ reply: ComputerDeskWire.AskReply, peer: NearbyComputer, agreement: ComputerLinkHandshake.Agreement
    ) {
        let identity = ComputerIdentity(name: reply.computer.name, platform: reply.computer.platform)
        let named = NearbyComputer(
            machineID: peer.machineID, name: identity.name, platform: identity.platform, address: peer.address
        )
        sent = ComputerDeskOutgoing(id: reply.request, peer: named, agreement: agreement, started: clock())
        outgoing = ComputerLinkRequest(
            id: reply.request, name: named.name, platform: named.platform, code: agreement.code,
            expiresAt: clock().addingTimeInterval(ComputerDeskWire.lifetime), progress: .comparing
        )
    }

    public func cancelOutgoing() async {
        let previous = sent
        let progress = outgoing?.progress
        generation = UUID()
        sent = nil
        outgoing = nil
        guard let previous, isEnabled, progress == .comparing || progress == .waiting else { return }
        do { _ = try await say(previous, .cancel) } catch {
            networkError = (error as? ComputerLinkError)?.message ?? "The link request could not be cancelled"
        }
    }

    func say(_ request: ComputerDeskOutgoing, _ says: ComputerDeskWire.Says) async throws -> OrderedJSONObject {
        let box = ComputerLinkBox(secret: request.agreement.secret, purpose: .link)
        let asked: OrderedJSONObject = ["says": .string(says.rawValue), "url": ownURL().map { .string($0) } ?? .null]
        let sealed = try box.seal(asked, .request)
        let body = ComputerDeskWire.ResultBody(request: request.id, box: sealed)
        let data = try await client.linkStep(address: request.peer.address, path: ComputerDeskWire.result, body: body)
        guard let text = try? OrderedJSON.parse(data).objectValue?["box"]?.stringValue,
              let reply = box.open(text, .reply) else {
            throw ComputerLinkError(.refused, "the answer could not be verified")
        }
        return reply
    }

    func checkGeneration(_ token: UUID) throws {
        try requireEnabled()
        guard generation == token else { throw CancellationError() }
    }
}
