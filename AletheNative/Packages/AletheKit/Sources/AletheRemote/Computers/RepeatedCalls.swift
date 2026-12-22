import AletheIntegrations
import Foundation

struct RepeatedCalls {
    typealias Answer = Result<OrderedJSON, ComputerLinkError>

    static let kept: TimeInterval = 300
    static let requestLimit = 128

    private var known: [String: (arrivedAt: Date, answer: Task<Answer, Never>)] = [:]

    mutating func once(
        _ request: String, of link: String, at now: Date, run: @escaping @Sendable () async -> Answer
    ) -> Task<Answer, Never> {
        known = known.filter { now.timeIntervalSince($0.value.arrivedAt) < Self.kept }
        let key = "\(link) \(request)"
        if let earlier = known[key] { return earlier.answer }
        let answer = Task { await run() }
        known[key] = (now, answer)
        return answer
    }
}
