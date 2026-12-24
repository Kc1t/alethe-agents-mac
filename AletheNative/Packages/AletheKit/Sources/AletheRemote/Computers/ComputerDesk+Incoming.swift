import AletheIntegrations
import CryptoKit
import Foundation

extension ComputerDesk {
    public func route(_ request: RemoteRequest) async -> RemoteResponse? {
        guard request.path.hasPrefix(ComputerDeskWire.prefix) else { return nil }
        guard isEnabled, gate.isEnabled else { return .error(403, ComputerDeskWire.off) }
        let routes = [ComputerDeskWire.ask, ComputerDeskWire.show, ComputerDeskWire.result]
        guard routes.contains(request.path) else { return nil }
        guard request.method == "POST" else { return .error(404, "Not found") }
        guard request.body.count <= RemoteLimits.maxBody,
              let address = RemoteHost.peerIP(request.peerAddress) else { return .error(401, ComputerDeskWire.over) }
        if request.path == ComputerDeskWire.ask { return answerAsk(request.body, address: address) }
        if request.path == ComputerDeskWire.show { return answerShow(request.body, address: address) }
        let previous = store.computers
        let response = answerResult(request.body, address: address)
        reload()
        if previous != linked { await changed() }
        return response
    }

    func answerAsk(_ body: Data, address: String) -> RemoteResponse {
        let now = clock()
        asks = asks.mapValues { $0.filter { now.timeIntervalSince($0) < ComputerDeskWire.rateWindow } }
            .filter { !$0.value.isEmpty }
        let recent = asks[address] ?? []
        guard recent.count < ComputerDeskWire.requestsPerWindow else {
            return .error(429, "Too many link requests: wait a while")
        }
        asks[address] = recent + [now]
        guard let ask = try? JSONDecoder().decode(ComputerDeskWire.Ask.self, from: body) else { return over() }
        guard ask.version == ComputerDeskWire.version else { return .error(404, "That version cannot link here") }
        guard ask.computer.plausible, let commitment = ComputerDeskWire.value(ask.commitment) else { return over() }
        guard ask.computer.machineId != store.machineID else { return .error(400, "That is this same computer") }
        guard hasRoom(for: ask.computer.machineId) else { return .error(409, "Too many computers are linked there") }
        if let open = received, open.isOpen(at: now),
           open.address != address || open.caller.machineId != ask.computer.machineId {
            return .error(429, "Another link request is open there")
        }
        return beginIncoming(ask, commitment: commitment, address: address)
    }

    func beginIncoming(_ ask: ComputerDeskWire.Ask, commitment: Data, address: String) -> RemoteResponse {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let own = caller().side(key: key.publicKey.rawRepresentation, nonce: ComputerDeskWire.nonce())
        let id = RemoteText.randomToken(length: ComputerLinkHost.linkIDLength)
        received = ComputerDeskIncoming(
            id: id, address: address, caller: ask.computer, started: clock(), commitment: commitment,
            privateKey: key, own: own
        )
        refreshIncoming()
        let reply = ComputerDeskWire.AskReply(
            request: id, computer: caller(), key: own.key.base64EncodedString(), nonce: own.nonce.base64EncodedString()
        )
        return .json(200, encoding: reply)
    }

    func answerShow(_ body: Data, address: String) -> RemoteResponse {
        guard let show = try? JSONDecoder().decode(ComputerDeskWire.Show.self, from: body),
              var open = find(show.request, address: address), let privateKey = open.privateKey else { return over() }
        guard let key = ComputerDeskWire.value(show.key), let nonce = ComputerDeskWire.value(show.nonce) else {
            received = nil
            refreshIncoming()
            return over()
        }
        let asks = open.caller.side(key: key, nonce: nonce)
        guard asks.commitment == open.commitment,
              let agreed = try? ComputerLinkHandshake.agree(
                privateKey: privateKey, asks: asks, answers: open.own, role: .answers
              ) else {
            received = nil
            refreshIncoming()
            return over()
        }
        open.privateKey = nil
        open.agreement = agreed
        open.stage = .shown
        received = open
        refreshIncoming()
        return .json(200, encoding: [String: String]())
    }

    func find(_ id: String, address: String) -> ComputerDeskIncoming? {
        guard let open = received, open.id == id, open.address == address, !open.isOver(at: clock()) else { return nil }
        return open
    }

    func hasRoom(for machine: String) -> Bool {
        store.computers.filter { $0.machineId != machine }.count < LinkedComputerStore.limit
    }

    func over() -> RemoteResponse { .error(401, ComputerDeskWire.over) }
}
