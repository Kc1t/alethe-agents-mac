import Foundation

extension ComputerLinkClient {
    func gated(_ gate: ComputerLinkGate) -> ComputerLinkClient {
        var client = self
        client.gate = gate
        return client
    }

    func checkGate() throws(ComputerLinkError) {
        guard gate?.isEnabled != false else { throw ComputerLinkError(.refused, ComputerLinkGate.disabledHere) }
    }

    func linkStep<Body: Encodable>(
        address: String, path: String, body: Body
    ) async throws -> Data {
        try checkGate()
        guard let parts = URLComponents(string: address), parts.scheme == "http", let host = parts.host,
              RemoteHost.normalizedIP(host) != nil, parts.port != nil,
              parts.user == nil, parts.password == nil, let url = URL(string: address + path) else {
            throw ComputerLinkError(.invalidLink, "that is not a link from another Alethe")
        }
        var request = URLRequest(url: url, timeoutInterval: ComputerDeskWire.stepTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        guard (request.httpBody?.count ?? 0) <= RemoteLimits.maxBody else {
            throw ComputerLinkError(.refused, "that is too long to send to another computer")
        }
        let answer: (status: Int, body: Data)
        do { answer = try await transport(request) } catch {
            throw ComputerLinkError(
                Self.neverConnected.contains((error as? URLError)?.code) ? .unreachable : .unanswered,
                "\(address) did not answer: Alethe must be open there, with remote control on"
            )
        }
        try checkGate()
        guard answer.status == 200 else { throw Self.failure(answer.status, answer.body, name: address) }
        guard answer.body.count <= RemoteLimits.maxBody else {
            throw ComputerLinkError(.unsupported, "an unknown answer")
        }
        return answer.body
    }
}
