import AletheIntegrations
import Foundation

extension ComputerDesk {
    public func poll() async {
        guard isEnabled, !polling else { return }
        polling = true
        defer { polling = false }
        refreshIncoming()
        guard let request = sent, let progress = outgoing?.progress,
              progress == .comparing || progress == .waiting else { return }
        guard clock().timeIntervalSince(request.started) < ComputerDeskWire.lifetime else {
            outgoing?.progress = .expired
            return
        }
        let token = generation
        let says: ComputerDeskWire.Says = progress == .waiting ? .same : .wait
        do {
            let reply = try await say(request, says)
            try checkGeneration(token)
            let previous = store.computers
            try await consume(reply, request: request, says: says)
            reload()
            if previous != linked { await changed() }
        } catch {
            guard token == generation, isEnabled else { return }
            let failure = error as? ComputerLinkError ?? ComputerLinkError(.refused, "an unknown answer")
            if failure.isSilence { return }
            outgoing?.progress = failure.reason == .expiredLink ? .expired : .failed(failure)
        }
    }

    func consume(
        _ reply: OrderedJSONObject, request: ComputerDeskOutgoing, says: ComputerDeskWire.Says
    ) async throws {
        let outcome = reply["outcome"]?.stringValue.flatMap(ComputerDeskWire.Outcome.init(rawValue:))
        if outcome == .waiting || outcome == .accepted { return }
        if outcome == .refused {
            outgoing?.progress = .refused
            return
        }
        guard outcome == .linked, says == .same, let id = reply["id"]?.stringValue,
              let host = URLComponents(string: request.peer.address)?.host else {
            throw ComputerLinkError(.refused, "an unknown answer")
        }
        let computer = LinkedComputer(
            id: id, machineId: request.peer.machineID, name: request.peer.name, platform: request.peer.platform,
            url: ComputerLinkHost.address(reply["url"]?.stringValue, from: host) ?? ComputerDeskWire.fallbackURL(host),
            linkedAt: clock(), secret: request.agreement.secret
        )
        try await client.keep(computer)
        outgoing?.progress = .linked
    }

    func startTimer() {
        guard automaticPolling, timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: ComputerDeskWire.pollInterval) } catch { return }
                guard let self, self.isEnabled else { return }
                await self.settleNetwork()
                self.repeatAnnouncement()
            }
        }
        following = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: ComputerDeskWire.pollInterval) } catch { return }
                guard let self, self.isEnabled else { return }
                await self.poll()
            }
        }
    }

    func repeatAnnouncement() {
        guard screenOpen, runningAddress != nil,
              clock().timeIntervalSince(saidAt) >= ComputerDeskWire.repeatSeconds else { return }
        saidAt = clock()
        do { try network.repeatAnnouncement() } catch {
            networkError = "The network could not be searched"
        }
    }

    func settleNetwork() async {
        guard !settling else { return }
        settling = true
        defer { settling = false }
        refreshIncoming()
        let holdsAccepted = incoming?.progress == .waiting
        let wanted = isEnabled && (screenOpen || remoteOn || holdsAccepted) ? localAddress : nil
        if runningAddress == wanted {
            network.setBrowsing(screenOpen && isEnabled ? .active : .inactive)
            return
        }
        network.stop()
        runningAddress = nil
        found = []
        guard let wanted else { return }
        await startNetwork(wanted)
    }

    func startNetwork(_ address: String) async {
        let token = generation
        let configuration = ComputerDeskNetworkConfiguration(
            localAddress: address, machineID: store.machineID, identity: identity,
            route: { [weak self] request in await self?.route(request) ?? .error(404, "Not found") },
            found: { [weak self] peers in await self?.updateFound(peers) }
        )
        do {
            try await network.start(configuration)
            guard token == generation, isEnabled, localAddress == address else {
                network.stop()
                return
            }
            runningAddress = address
            networkError = nil
            saidAt = clock()
            network.setBrowsing(screenOpen ? .active : .inactive)
        } catch {
            network.stop()
            guard token == generation, isEnabled else { return }
            networkError = "The network could not be searched"
        }
    }

    func updateFound(_ peers: [NearbyComputer]) {
        guard screenOpen, isEnabled else { return }
        found = Array(peers.filter { $0.machineID != store.machineID }
            .sorted { ($0.name, $0.machineID) < ($1.name, $1.machineID) }.prefix(ComputerDeskWire.maximumFound))
    }
}
