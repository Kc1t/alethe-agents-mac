@testable import AletheTerminal
import Foundation
import Synchronization
import Testing

struct ResourceReadingTests {
    private final class Calls: Sendable {
        let footprints = Mutex<[pid_t: Int]>([:])
        let commands = Mutex(0)
        let ports = Mutex(0)
        let parents = Mutex(0)
    }

    private func probe(_ calls: Calls) -> ResourceProbe {
        let tree: [pid_t: pid_t] = [10: 1, 11: 10, 12: 11, 20: 1, 21: 20, 99: 1]
        return ResourceProbe(
            parents: {
                calls.parents.withLock { $0 += 1 }
                return tree
            },
            footprintMB: { pid in
                calls.footprints.withLock { $0[pid, default: 0] += 1 }
                return Double(pid)
            },
            name: { "p\($0)" },
            command: { pid in
                calls.commands.withLock { $0 += 1 }
                return "run \(pid)"
            },
            ports: { _ in
                calls.ports.withLock { $0 += 1 }
                return [3000]
            },
            system: { SystemResources.Memory(totalMB: 16_000, availableMB: 8_000) })
    }

    @Test func eachProcessIsMeasuredOncePerCycle() {
        let calls = Calls()
        let reading = ResourceReading.sample([10, 20], app: 99, details: false, probe: probe(calls))
        #expect(calls.parents.withLock { $0 } == 1)
        #expect(calls.footprints.withLock { $0 } == [10: 1, 11: 1, 12: 1, 20: 1, 21: 1, 99: 1])
        #expect(reading.memory[10] == 33)
        #expect(reading.counts[10] == 3)
        #expect(reading.children[10]?.map(\.memoryMB) == [11, 12])
        #expect(reading.appMB == 99)
    }

    @Test func argumentsAndPortsAreReadOnlyWhileTheListIsOpen() {
        let calls = Calls()
        let closed = ResourceReading.sample([10, 20], app: 99, details: false, probe: probe(calls))
        #expect(calls.commands.withLock { $0 } == 0)
        #expect(calls.ports.withLock { $0 } == 0)
        #expect(closed.children[10]?.map(\.command) == ["", ""])
        #expect(closed.children[10]?.map(\.name) == ["p11", "p12"])
        let open = ResourceReading.sample([10, 20], app: 99, details: true, probe: probe(calls))
        #expect(calls.commands.withLock { $0 } == 3)
        #expect(calls.ports.withLock { $0 } == 3)
        #expect(open.children[20]?.first?.ports == [3000])
    }
}
