import AletheIntegrations
import Foundation

public struct ComputerLinkHandler: Sendable {
    public typealias Call = @Sendable (
        _ link: String, _ tool: String, _ arguments: OrderedJSONObject
    ) async throws -> OrderedJSON

    var isAllowed: @Sendable () async -> Bool
    var call: Call
    var changed: @Sendable () async -> Void

    public init(isAllowed: @escaping @Sendable () async -> Bool, call: @escaping Call,
                changed: @escaping @Sendable () async -> Void) {
        self.isAllowed = isAllowed
        self.call = call
        self.changed = changed
    }
}

public actor ComputerLinkHost {
    static let clockTolerance: TimeInterval = 120
    static let callsPerMinute = 120
    static let replyLimit = 512 * 1024
    static let secretLength = 43
    static let linkIDLength = 21
    static let hello = "hello"
    static let goodbye = "goodbye"
    static let notAllowed = "that computer does not let linked computers control it: "
        + "turn it on there, in Remote control settings"
    static let closed = "Pairing window is closed"
    static let notLinked = "This computer is not linked"

    private let gate: ComputerLinkGate?
    private let store: LinkedComputerStore
    private let identity: ComputerIdentity
    private let handler: ComputerLinkHandler
    private let clock: @Sendable () -> Date
    private var seen: [String: Date] = [:]
    private var calls: [String: [Date]] = [:]
    private var repeated = RepeatedCalls()

    public init(store: LinkedComputerStore, identity: ComputerIdentity, handler: ComputerLinkHandler,
                now: @escaping @Sendable () -> Date = { Date() }, gate: ComputerLinkGate? = nil) {
        self.gate = gate
        self.store = store
        self.identity = identity.resolvingLocalName()
        self.handler = handler
        clock = now
    }

    func route(_ request: RemoteRequest, hub: RemoteHub) async -> RemoteResponse? {
        if request.path.hasPrefix(ComputerDeskWire.prefix), gate?.isEnabled == false {
            return .error(403, ComputerDeskWire.off)
        }
        guard request.method == "POST" else { return nil }
        if request.path == "/api/computers/pair" { return await pair(request, hub: hub) }
        return request.path == "/api/computers/call" ? await call(request, hub: hub) : nil
    }

    private func pair(_ request: RemoteRequest, hub: RemoteHub) async -> RemoteResponse {
        guard let token = await hub.openPairingToken else { return await refused(request, hub, Self.closed) }
        let sealed = ComputerLinkBox(secret: token, purpose: .pair)
        guard let box = Self.member("box", of: request), let asked = sealed.open(box, .request),
              let machine = asked["from"]?.stringValue, let name = asked["name"]?.stringValue,
              let platform = asked["platform"]?.stringValue
        else { return await refused(request, hub, "Invalid pairing token") }
        guard machine != store.machineID else { return .error(409, "That is this same computer") }
        guard await hub.consumePairingToken(token) else { return await refused(request, hub, Self.closed) }
        await hub.clearAuthFailures(request.peerAddress)
        let caller = ComputerIdentity(name: name, platform: platform)
        let link = LinkedComputer(
            id: RemoteText.randomToken(length: Self.linkIDLength), machineId: machine, name: caller.name,
            platform: caller.platform, url: Self.address(asked["url"]?.stringValue, from: request.peerAddress),
            linkedAt: clock(), secret: RemoteText.randomToken(length: Self.secretLength)
        )
        do throws(ComputerLinkError) { try store.add(link) } catch { return .error(409, error.message) }
        await handler.changed()
        var own: OrderedJSONObject = ["machineId": .string(store.machineID), "name": .string(identity.name)]
        own["platform"] = .string(identity.platform)
        own["url"] = await hub.info().httpURL.map { .string($0) } ?? .null
        return Self.sealed(["id": .string(link.id), "secret": .string(link.secret), "computer": .object(own)], sealed)
    }

    private func call(_ request: RemoteRequest, hub: RemoteHub) async -> RemoteResponse {
        guard let id = Self.member("id", of: request), let box = Self.member("box", of: request),
              let link = store.computers.first(where: { $0.id == id }) else {
            return await refused(request, hub, Self.notLinked)
        }
        let sealed = ComputerLinkBox(secret: link.secret, purpose: .call)
        guard let asked = sealed.open(box, .request) else { return await refused(request, hub, Self.notLinked) }
        await hub.clearAuthFailures(request.peerAddress)
        await hub.touchActivity()
        var reply: OrderedJSONObject = ["nonce": asked["nonce"] ?? .null]
        do throws(ComputerLinkError) {
            try accept(asked, from: link)
            if let url = Self.address(asked["url"]?.stringValue, from: request.peerAddress) {
                store.move(link.id, to: url)
            }
            reply["result"] = try await answer(asked, link: link)
        } catch {
            reply["error"] = .string(error.message)
        }
        let response = Self.sealed(reply, sealed)
        guard response.body.count <= Self.replyLimit else {
            let error: OrderedJSON = "the answer is too large to send: ask for less"
            return Self.sealed(["nonce": asked["nonce"] ?? .null, "error": error], sealed)
        }
        return response
    }

    private func accept(_ asked: OrderedJSONObject, from link: LinkedComputer) throws(ComputerLinkError) {
        let now = clock()
        guard asked["from"]?.stringValue == link.machineId, link.machineId != store.machineID else {
            throw ComputerLinkError(.refused, "that call did not come from the linked computer")
        }
        guard let nonce = asked["nonce"]?.stringValue, !nonce.isEmpty, let time = asked["time"]?.doubleValue,
              abs(now.timeIntervalSince1970 - time / 1_000) <= Self.clockTolerance else {
            throw ComputerLinkError(.refused, "the clocks of the two computers are too far apart")
        }
        seen = seen.filter { now.timeIntervalSince($0.value) <= Self.clockTolerance * 2 }
        guard seen.updateValue(now, forKey: "\(link.id) \(nonce)") == nil else {
            throw ComputerLinkError(.refused, "that call was already answered")
        }
        let recent = (calls[link.id] ?? []).filter { now.timeIntervalSince($0) < 60 }
        guard recent.count < Self.callsPerMinute else {
            throw ComputerLinkError(.refused, "too many calls to that computer: wait a minute")
        }
        calls[link.id] = recent + [now]
    }

    private func answer(
        _ asked: OrderedJSONObject, link: LinkedComputer
    ) async throws(ComputerLinkError) -> OrderedJSON {
        let tool = asked["tool"]?.stringValue ?? ""
        let allowed = await handler.isAllowed()
        if tool == Self.hello {
            return ["name": .string(identity.name), "platform": .string(identity.platform),
                    "allowsControl": .bool(allowed)]
        }
        if tool == Self.goodbye {
            store.remove(link.id)
            await handler.changed()
            return .object([:])
        }
        guard allowed else { throw ComputerLinkError(.refused, Self.notAllowed) }
        return try await run(tool, asked, link: link.id)
    }

    private func run(
        _ tool: String, _ asked: OrderedJSONObject, link: String
    ) async throws(ComputerLinkError) -> OrderedJSON {
        let arguments = asked["arguments"]?.objectValue ?? [:]
        let call = handler.call
        let run = { @Sendable () async -> RepeatedCalls.Answer in
            do {
                return .success(try await call(link, tool, arguments))
            } catch {
                return .failure(ComputerLinkError(.refused, String(describing: error)))
            }
        }
        guard let request = asked["request"]?.stringValue else { return try await run().get() }
        guard request.utf8.count <= RepeatedCalls.requestLimit else {
            throw ComputerLinkError(.refused, "that call has too long a request")
        }
        return try await repeated.once(request, of: link, at: clock(), run: run).value.get()
    }

    private func refused(_ request: RemoteRequest, _ hub: RemoteHub, _ message: String) async -> RemoteResponse {
        await hub.recordAuthFailure(request.peerAddress)
        return .error(401, message)
    }

    private static func member(_ key: String, of request: RemoteRequest) -> String? {
        try? OrderedJSON.parse(request.body).objectValue?[key]?.stringValue
    }

    private static func sealed(_ object: OrderedJSONObject, _ box: ComputerLinkBox) -> RemoteResponse {
        guard let text = try? box.seal(object, .reply) else { return .error(500, "Internal error") }
        return .json(200, encoding: ["box": text], sizeLimit: .large)
    }

    static func address(_ url: String?, from peer: String) -> String? {
        guard let url, let parts = URLComponents(string: url), parts.scheme == "http",
              let host = parts.host, let port = parts.port,
              let named = RemoteHost.normalizedIP(host), named == RemoteHost.peerIP(peer) else { return nil }
        return "http://\(host):\(port)"
    }
}
