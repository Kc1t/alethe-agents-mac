import Darwin
import dnssd
import Foundation

extension ComputerDeskDiscovery {
    nonisolated static let registerReply: DNSServiceRegisterReply = { _, _, error, _, _, _, context in
        guard let context else { return }
        let owner = Unmanaged<ComputerDeskDiscovery>.fromOpaque(context).takeUnretainedValue()
        Task { @MainActor in
            if error != kDNSServiceErr_NoError {
                owner.failure = ComputerLinkError(.unreachable, "the network could not be searched")
            }
        }
    }

    nonisolated static let recordReply: DNSServiceRegisterRecordReply = { _, _, _, error, context in
        guard let context else { return }
        let owner = Unmanaged<ComputerDeskDiscovery>.fromOpaque(context).takeUnretainedValue()
        Task { @MainActor in
            if error != kDNSServiceErr_NoError {
                owner.failure = ComputerLinkError(.unreachable, "the network could not be searched")
            }
        }
    }

    nonisolated static let browseReply: DNSServiceBrowseReply = { _, flags, _, error, name, type, domain, context in
        guard error == kDNSServiceErr_NoError, let name, let type, let domain, let context else { return }
        let lookup = Unmanaged<ComputerDeskDNSLookup>.fromOpaque(context).takeUnretainedValue()
        let serviceName = String(cString: name)
        let serviceType = String(cString: type)
        let serviceDomain = String(cString: domain)
        let change: Change = flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0 ? .added : .removed
        Task { @MainActor in
            lookup.discovery?.browseEvent(
                name: serviceName, type: serviceType, domain: serviceDomain,
                change: change, generation: lookup.generation
            )
        }
    }

    nonisolated static let resolveReply: DNSServiceResolveReply = { _, _, _, error, _, host, port, size, txt, context in
        guard error == kDNSServiceErr_NoError, let host, let context else { return }
        let lookup = Unmanaged<ComputerDeskDNSLookup>.fromOpaque(context).takeUnretainedValue()
        let hostname = String(cString: host)
        let record = txt.map { Data(bytes: $0, count: Int(size)) } ?? Data()
        Task { @MainActor in
            lookup.discovery?.resolved(lookup, host: hostname, port: UInt16(bigEndian: port), txt: record)
        }
    }

    nonisolated static let addressReply: DNSServiceGetAddrInfoReply = { _, flags, _, error, _, address, _, context in
        guard error == kDNSServiceErr_NoError, let address, let context else { return }
        let lookup = Unmanaged<ComputerDeskDNSLookup>.fromOpaque(context).takeUnretainedValue()
        var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let result = getnameinfo(address, socklen_t(address.pointee.sa_len), &buffer,
                                 socklen_t(buffer.count), nil, 0, NI_NUMERICHOST)
        guard result == 0 else { return }
        let addressText = RemoteHost.addressString(buffer)
        let change: Change = flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0 ? .added : .removed
        Task { @MainActor in lookup.discovery?.addressed(lookup, addressText: addressText, change: change) }
    }
}
