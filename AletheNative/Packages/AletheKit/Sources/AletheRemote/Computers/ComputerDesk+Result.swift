import AletheIntegrations
import Foundation

extension ComputerDesk {
    func answerResult(_ body: Data, address: String) -> RemoteResponse {
        guard let result = try? JSONDecoder().decode(ComputerDeskWire.ResultBody.self, from: body),
              let open = find(result.request, address: address), let agreed = open.agreement else { return over() }
        let box = ComputerLinkBox(secret: agreed.secret, purpose: .link)
        guard let asked = box.open(result.box, .request), let text = asked["says"]?.stringValue,
              let says = ComputerDeskWire.Says(rawValue: text) else { return over() }
        do {
            let reply = try resultReply(open, says: says, url: asked["url"]?.stringValue)
            let sealed = try box.seal(reply, .reply)
            return .json(200, encoding: ["box": sealed])
        } catch {
            return .error(500, (error as? ComputerLinkError)?.message ?? "Internal error")
        }
    }

    func resultReply(
        _ open: ComputerDeskIncoming, says: ComputerDeskWire.Says, url: String?
    ) throws -> OrderedJSONObject {
        var reply: OrderedJSONObject = ["url": ownURL().map { .string($0) } ?? .null]
        if case .linked(let id) = open.stage {
            reply["outcome"] = .string(ComputerDeskWire.Outcome.linked.rawValue)
            reply["id"] = .string(id)
            return reply
        }
        if says == .cancel {
            received = nil
            refreshIncoming()
            return ["outcome": .string(ComputerDeskWire.Outcome.refused.rawValue)]
        }
        var outcome = ComputerDeskWire.Outcome.waiting
        if case .refused = open.stage { outcome = .refused }
        if case .accepted = open.stage {
            outcome = .accepted
            if says == .same {
                let id = try keepIncoming(open, url: url)
                reply["id"] = .string(id)
                outcome = .linked
            }
        }
        reply["outcome"] = .string(outcome.rawValue)
        return reply
    }

    func keepIncoming(_ open: ComputerDeskIncoming, url: String?) throws -> String {
        guard let agreement = open.agreement else { throw ComputerLinkError(.expiredLink, ComputerDeskWire.over) }
        let identity = ComputerIdentity(name: open.caller.name, platform: open.caller.platform)
        let id = RemoteText.randomToken(length: ComputerLinkHost.linkIDLength)
        let computer = LinkedComputer(
            id: id, machineId: open.caller.machineId, name: identity.name, platform: identity.platform,
            url: ComputerLinkHost.address(url, from: open.address) ?? ComputerDeskWire.fallbackURL(open.address),
            linkedAt: clock(), secret: agreement.secret
        )
        try store.add(computer)
        var next = open
        next.stage = .linked(id)
        received = next
        refreshIncoming()
        return id
    }
}
