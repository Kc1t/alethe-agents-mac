extension RemoteHub {
    public var pairingURL: String? {
        guard pairingRemaining > 0, httpPort != 0 else { return nil }
        return "http://\(host):\(httpPort)/?pair=\(pairingToken)"
    }

    var openPairingToken: String? { pairingRemaining > 0 ? pairingToken : nil }

    func consumePairingToken(_ token: String) -> Bool {
        guard pairingRemaining > 0, RemoteText.tokensEqual(token, pairingToken) else { return false }
        closePairingWindow()
        return true
    }

    public func setHasLinkedComputers(_ value: Bool) { hasLinkedComputers = value }
}
