import Darwin
import dnssd
import Foundation

extension ComputerDeskDiscovery {
    func startBrowsing() throws {
        var reference: DNSServiceRef?
        let lookup = ComputerDeskDNSLookup(discovery: self, name: instance, generation: browseGeneration)
        let context = Unmanaged.passUnretained(lookup).toOpaque()
        try check(DNSServiceBrowse(&reference, 0, interfaceIndex, ComputerDeskWire.service,
                                   "local.", Self.browseReply, context))
        guard let reference else { throw ComputerLinkError(.unreachable, "the network could not be searched") }
        browsing = try ComputerDeskDNSOperation(reference, context: lookup)
    }

    func browseEvent(name: String, type: String, domain: String, change: Change, generation: UUID) {
        guard active, browsing != nil, generation == browseGeneration else { return }
        let fullName = "\(name).\(type)\(domain)"
        guard name != instance else { return }
        if change == .removed {
            resolving.removeValue(forKey: fullName)
            addressing.removeValue(forKey: fullName)
            peers.removeValue(forKey: fullName)
            publish()
            return
        }
        guard resolving[fullName] == nil, addressing[fullName] == nil,
              resolving.count + addressing.count + peers.count < ComputerDeskWire.maximumFound else { return }
        let lookup = ComputerDeskDNSLookup(discovery: self, name: fullName, generation: browseGeneration)
        var reference: DNSServiceRef?
        let error = DNSServiceResolve(
            &reference, 0, interfaceIndex, name, type, domain, Self.resolveReply,
            Unmanaged.passUnretained(lookup).toOpaque()
        )
        do {
            try check(error)
            guard let reference else { return }
            resolving[fullName] = try ComputerDeskDNSOperation(reference, context: lookup)
        } catch { failure = ComputerLinkError(.unreachable, "the network could not be searched") }
    }

    func resolved(_ lookup: ComputerDeskDNSLookup, host: String, port: UInt16, txt: Data) {
        guard active, browsing != nil, lookup.generation == browseGeneration,
              (resolving[lookup.name]?.context as? ComputerDeskDNSLookup)?.token == lookup.token else { return }
        resolving.removeValue(forKey: lookup.name)
        let properties = NetService.dictionary(fromTXTRecord: txt)
        func text(_ key: String) -> String? { properties[key].flatMap { String(data: $0, encoding: .utf8) } }
        guard text("v") == String(ComputerDeskWire.version), let machine = text("id"),
              let name = text("name"), let platform = text("os"), port != 0 else { return }
        let caller = ComputerDeskWire.Caller(machineId: machine, name: name, platform: platform)
        guard caller.plausible, machine != configuration.machineID else { return }
        let address = ComputerDeskDNSLookup(
            discovery: self, name: lookup.name, generation: lookup.generation, caller: caller, port: port
        )
        var reference: DNSServiceRef?
        let error = DNSServiceGetAddrInfo(
            &reference, DNSServiceFlags(kDNSServiceFlagsTimeout), interfaceIndex,
            DNSServiceProtocol(kDNSServiceProtocol_IPv4), host, Self.addressReply,
            Unmanaged.passUnretained(address).toOpaque()
        )
        do {
            try check(error)
            guard let reference else { return }
            addressing[lookup.name] = try ComputerDeskDNSOperation(reference, context: address)
        } catch { failure = ComputerLinkError(.unreachable, "the network could not be searched") }
    }

    func addressed(_ lookup: ComputerDeskDNSLookup, addressText: String, change: Change) {
        guard active, browsing != nil, lookup.generation == browseGeneration,
              (addressing[lookup.name]?.context as? ComputerDeskDNSLookup)?.token == lookup.token,
              let caller = lookup.caller, let port = lookup.port else { return }
        guard !RemoteHost.isTailscaleRange(addressText),
              addressText != "127.0.0.1", addressText != "0.0.0.0" else { return }
        if change == .removed {
            peers.removeValue(forKey: lookup.name)
            publish()
            return
        }
        let identity = ComputerIdentity(name: caller.name, platform: caller.platform)
        let found = NearbyComputer(machineID: caller.machineId, name: identity.name,
                                   platform: identity.platform, address: "http://\(addressText):\(port)")
        if let previous = peers[lookup.name], previous.address < found.address { return }
        peers[lookup.name] = found
        publish()
    }

    func publish() {
        let peers = Array(peers.values)
        let callback = configuration.found
        Task { await callback(peers) }
    }
}
