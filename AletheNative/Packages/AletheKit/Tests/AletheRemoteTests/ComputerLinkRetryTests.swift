import AletheIntegrations
@testable import AletheRemote
import Foundation
import Synchronization
import Testing

private final class Line: Sendable {
    enum Fault { case none, answerLost, neverConnected }

    let faults: Mutex<[Fault]>
    let last: Fault
    let addresses = Mutex<[String]>([])
    let boxes = Mutex<[String]>([])

    init(_ faults: [Fault], then last: Fault = .none) {
        self.faults = Mutex(faults)
        self.last = last
    }

    func client(from here: Machine, to there: Machine) -> ComputerLinkClient {
        let ownURL = { @Sendable () async -> String? in "http://127.0.0.1:9350" }
        var client = ComputerLinkClient(store: here.store, identity: here.identity, ownURL: ownURL) { request in
            let fault = self.faults.withLock { $0.isEmpty ? self.last : $0.removeFirst() }
            self.addresses.withLock { $0.append(request.url?.host() ?? "") }
            let body = try OrderedJSON.parse(request.httpBody ?? Data()).objectValue
            self.boxes.withLock { $0.append(body?["box"]?.stringValue ?? "") }
            if fault == .neverConnected { throw URLError(.cannotConnectToHost) }
            let answer = await there.answer(request)
            if fault == .answerLost { throw URLError(.timedOut) }
            return answer
        }
        client.patience = .init(limit: .milliseconds(200), attempt: .milliseconds(100), pause: .milliseconds(5))
        return client
    }

    func asked(_ computer: LinkedComputer, _ key: String) -> [String?] {
        let box = ComputerLinkBox(secret: computer.secret, purpose: .call)
        return boxes.withLock { $0 }.map { box.open($0, .request)?[key]?.stringValue }
    }
}

@Suite struct ComputerLinkRetryTests {
    private let mac = Machine("Mac"), tower = Machine("Tower")

    private func linked() async throws -> LinkedComputer {
        try await mac.client(to: tower).link(await tower.open())
    }

    private var runs: Int { tower.received.withLock { $0.count } }

    @Test func aLostAnswerIsAskedAgainWithoutRunningTwice() async throws {
        let computer = try await linked()
        let line = Line([.answerLost, .neverConnected])
        let arguments: OrderedJSONObject = ["message": "go"]
        let reply = try await line.client(from: mac, to: tower)
            .call(computer, tool: "alethe_prompt_terminal", arguments: arguments)
        #expect(reply == ["echo": ["message": "go"]])
        #expect(runs == 1)
        let requests = line.asked(computer, "request")
        #expect(requests.count == 3)
        #expect(Set(requests).count == 1)
        #expect(requests.first??.count == 24)
        #expect(Set(line.asked(computer, "nonce")).count == 3)
    }

    @Test func aReadIsAskedAgainAndCarriesNoRequest() async throws {
        let computer = try await linked()
        let line = Line([.answerLost])
        _ = try await line.client(from: mac, to: tower).call(computer, tool: "alethe_terminals")
        #expect(runs == 2)
        #expect(line.asked(computer, "request") == [nil, nil])
    }

    @Test func whatMayHaveRunIsSaidWhenTheTimeIsOver() async throws {
        let computer = try await linked()
        let client = Line([], then: .answerLost).client(from: mac, to: tower)
        let change = await reason { _ = try await client.call(computer, tool: "alethe_open_terminal") }
        #expect(change == "Tower did not answer in time, so it may have run: check with alethe_terminals "
            + "or alethe_read_terminal there before sending it again")
        #expect(runs == 1)
        let read = await reason { _ = try await client.call(computer, tool: "alethe_terminals") }
        #expect(read.contains("did not answer: Alethe must be open there"))
    }

    @Test func aComputerThatIsOffIsToldAtOnce() async throws {
        let computer = try await linked()
        let line = Line([], then: .neverConnected)
        let client = line.client(from: mac, to: tower)
        let because = await reason { _ = try await client.call(computer, tool: "alethe_open_terminal") }
        #expect(because.contains("did not answer: Alethe must be open there"))
        #expect(line.addresses.withLock { $0.count } == 1)
    }

    @Test func aNewAddressIsUsedInTheNextTryAndToSayGoodbye() async throws {
        let computer = try await linked()
        let line = Line([])
        mac.store.move(computer.id, to: "http://10.0.0.7:9340")
        let client = line.client(from: mac, to: tower)
        _ = try await client.call(computer, tool: "alethe_terminals")
        await client.remove(computer)
        #expect(line.addresses.withLock { $0 } == ["10.0.0.7", "10.0.0.7"])
        #expect(tower.store.computers.isEmpty)
    }

    @Test func aLinkThatCannotBeKeptIsUndoneThere() async throws {
        for index in 0..<LinkedComputerStore.limit {
            try mac.store.add(LinkedComputer(id: "l\(index)", machineId: "m\(index)", name: "PC", platform: "linux",
                                             url: nil, linkedAt: Date(), secret: "s"))
        }
        #expect(await reason { _ = try await linked() }.contains("at most"))
        #expect(tower.store.computers.isEmpty)
    }

    @Test func aRefusalIsToldApartFromSilence() async throws {
        let computer = try await linked()
        tower.now.withLock { $0 = Date().addingTimeInterval(200) }
        let refused = await #expect(throws: ComputerLinkError.self) {
            _ = try await mac.client(to: tower).allowsControl(computer)
        }
        #expect(refused?.isSilence == false)
        #expect(refused?.message.contains("clocks") == true)
        let silent = await #expect(throws: ComputerLinkError.self) {
            _ = try await Line([.answerLost]).client(from: mac, to: tower).allowsControl(computer)
        }
        #expect(silent?.isSilence == true)
    }

    @Test func aRequestThatIsTooLongIsRefused() async throws {
        let computer = try await linked()
        let sealed = ComputerLinkBox(secret: computer.secret, purpose: .call)
        var asked: OrderedJSONObject = ["from": .string(mac.store.machineID), "nonce": "n", "tool": "alethe_describe"]
        asked["time"] = .integer(Int(Date().timeIntervalSince1970 * 1_000))
        asked["request"] = .string(String(repeating: "a", count: 129))
        let body: OrderedJSON = ["id": .string(computer.id), "box": .string(try sealed.seal(asked, .request))]
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:9340/api/computers/call")))
        request.httpBody = Data(body.compactRendered().utf8)
        let answer = try OrderedJSON.parse(await tower.answer(request).body).objectValue?["box"]?.stringValue
        #expect(sealed.open(try #require(answer), .reply)?["error"] == "that call has too long a request")
        #expect(runs == 0)
    }
}

@Suite struct RepeatedCallsTests {
    @Test func aRequestRunsOnceForEachLinkUntilItIsForgotten() async throws {
        var calls = RepeatedCalls()
        let runs = Mutex(0)
        let start = Date()
        let run = { @Sendable () async -> RepeatedCalls.Answer in
            let count = runs.withLock { $0 += 1; return $0 }
            try? await Task.sleep(for: .milliseconds(20))
            return .failure(ComputerLinkError(.refused, "failed \(count)"))
        }
        let first = calls.once("r", of: "l1", at: start, run: run)
        let whileRunning = calls.once("r", of: "l1", at: start, run: run)
        #expect(await first.value == whileRunning.value)
        let later = calls.once("r", of: "l1", at: start.addingTimeInterval(299), run: run)
        #expect(await later.value == first.value)
        #expect(runs.withLock { $0 } == 1)
        _ = await calls.once("r", of: "l2", at: start, run: run).value
        _ = await calls.once("r", of: "l1", at: start.addingTimeInterval(300), run: run).value
        #expect(runs.withLock { $0 } == 3)
    }
}
