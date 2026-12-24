import Darwin
import dnssd
import Foundation

@MainActor
final class ComputerDeskDiscovery {
    enum Change: Sendable { case added, removed }

    private static let instanceLength = 12
    private static let recordLifetime: UInt32 = 120
    let configuration: ComputerDeskNetworkConfiguration
    let port: UInt16
    var registration: ComputerDeskDNSOperation?
    var hostRecord: ComputerDeskDNSOperation?
    var browsing: ComputerDeskDNSOperation?
    var resolving: [String: ComputerDeskDNSOperation] = [:]
    var addressing: [String: ComputerDeskDNSOperation] = [:]
    var peers: [String: NearbyComputer] = [:]
    var interfaceIndex: UInt32 = 0
    var failure: ComputerLinkError?
    var active = false
    var browseGeneration = UUID()

    init(configuration: ComputerDeskNetworkConfiguration, port: UInt16) {
        self.configuration = configuration
        self.port = port
    }

    var instance: String {
        let characters = configuration.machineID.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let short = characters.prefix(Self.instanceLength)
        return "alethe-\(short.lowercased())"
    }

    func start() throws {
        interfaceIndex = Self.interfaceIndex(configuration.localAddress)
        guard interfaceIndex != 0 else { throw ComputerLinkError(.unreachable, "No local network interface") }
        active = true
        try registerHost()
        try registerService()
    }

    func registerHost() throws {
        var reference: DNSServiceRef?
        try check(DNSServiceCreateConnection(&reference))
        guard let reference else { throw ComputerLinkError(.unreachable, "the network could not be searched") }
        let operation = try ComputerDeskDNSOperation(reference)
        var record: DNSRecordRef?
        var address = in_addr()
        guard inet_pton(AF_INET, configuration.localAddress, &address) == 1 else {
            throw ComputerLinkError(.unreachable, "No local IPv4 network address")
        }
        let result = operation.withReference { reference in
            withUnsafePointer(to: &address) {
                DNSServiceRegisterRecord(
                    reference, &record, DNSServiceFlags(kDNSServiceFlagsUnique), interfaceIndex,
                    "\(instance).local.", UInt16(kDNSServiceType_A), UInt16(kDNSServiceClass_IN),
                    UInt16(MemoryLayout<in_addr>.size), $0, Self.recordLifetime, Self.recordReply,
                    Unmanaged.passUnretained(self).toOpaque()
                )
            }
        }
        try check(result)
        hostRecord = operation
    }

    func registerService() throws {
        let txt = textRecord
        var reference: DNSServiceRef?
        let result = txt.withUnsafeBytes {
            DNSServiceRegister(
                &reference, DNSServiceFlags(kDNSServiceFlagsNoAutoRename), interfaceIndex, instance,
                ComputerDeskWire.service, "local.", "\(instance).local.", port.bigEndian,
                UInt16(txt.count), $0.baseAddress, Self.registerReply, Unmanaged.passUnretained(self).toOpaque()
            )
        }
        try check(result)
        guard let reference else { throw ComputerLinkError(.unreachable, "the network could not be searched") }
        registration = try ComputerDeskDNSOperation(reference)
    }

    var textRecord: Data {
        let fields = ["id": configuration.machineID, "name": configuration.identity.name,
                      "os": configuration.identity.platform, "v": String(ComputerDeskWire.version)]
        return NetService.data(fromTXTRecord: fields.mapValues { Data($0.utf8) })
    }

    func repeatAnnouncement() throws {
        if let failure { throw failure }
        guard active, let registration else { return }
        try registration.check()
        let txt = textRecord
        let error = registration.withReference { reference in
            txt.withUnsafeBytes {
                DNSServiceUpdateRecord(reference, nil, 0, UInt16(txt.count), $0.baseAddress, 0)
            }
        }
        try check(error)
    }

    func setBrowsing(_ state: ComputerDeskBrowsing) {
        guard active else { return }
        if state == .inactive {
            browsing = nil
            resolving = [:]
            addressing = [:]
            peers = [:]
            browseGeneration = UUID()
            return
        }
        guard browsing == nil else { return }
        do { try startBrowsing() } catch {
            failure = ComputerLinkError(.unreachable, "the network could not be searched")
        }
    }

    func stop() {
        active = false
        browseGeneration = UUID()
        browsing = nil
        resolving = [:]
        addressing = [:]
        registration = nil
        hostRecord = nil
        peers = [:]
    }

    func check(_ error: DNSServiceErrorType) throws {
        guard error == kDNSServiceErr_NoError else {
            throw ComputerLinkError(.unreachable, "the network could not be searched")
        }
    }

    static func interfaceIndex(_ addressText: String) -> UInt32 {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0 else { return 0 }
        defer { freeifaddrs(addresses) }
        var cursor = addresses
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            guard let address = current.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(address, socklen_t(address.pointee.sa_len), &host,
                                     socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            if result == 0, RemoteHost.addressString(host) == addressText {
                let name = String(cString: current.pointee.ifa_name)
                guard !name.hasPrefix("utun") else { return 0 }
                return if_nametoindex(current.pointee.ifa_name)
            }
        }
        return 0
    }
}
