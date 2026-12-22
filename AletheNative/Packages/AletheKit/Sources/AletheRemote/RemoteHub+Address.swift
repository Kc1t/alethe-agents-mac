import Darwin

extension RemoteHub {
    public func hasMoved() async -> Bool {
        guard isEnabled, host == RemoteHost.loopback || !resolver.isOwn(host) else { return false }
        let next = await resolver.host(for: reachMode)
        return next != host && next != RemoteHost.loopback && resolver.isOwn(next)
    }
}

extension RemoteHost {
    static let loopback = "127.0.0.1"

    public static func isOwnAddress(_ host: String) -> Bool {
        guard let wanted = normalizedIP(host) else { return false }
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return false }
        defer { freeifaddrs(first) }
        return sequence(first: first) { $0?.pointee.ifa_next }
            .contains { $0?.pointee.ifa_addr.flatMap(numeric) == wanted }
    }

    private static func numeric(_ address: UnsafeMutablePointer<sockaddr>) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let length = socklen_t(address.pointee.sa_len), size = socklen_t(buffer.count)
        guard getnameinfo(address, length, &buffer, size, nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return addressString(buffer)
    }
}
