import Darwin
import Foundation

public struct ResourceProbe: Sendable {
    public var parents: @Sendable () -> [pid_t: pid_t]
    public var footprintMB: @Sendable (pid_t) -> Double
    public var name: @Sendable (pid_t) -> String
    public var command: @Sendable (pid_t) -> String
    public var ports: @Sendable (pid_t) -> [UInt16]
    public var system: @Sendable () -> SystemResources.Memory

    public init(parents: @escaping @Sendable () -> [pid_t: pid_t], footprintMB: @escaping @Sendable (pid_t) -> Double,
                name: @escaping @Sendable (pid_t) -> String, command: @escaping @Sendable (pid_t) -> String,
                ports: @escaping @Sendable (pid_t) -> [UInt16],
                system: @escaping @Sendable () -> SystemResources.Memory) {
        self.parents = parents
        self.footprintMB = footprintMB
        self.name = name
        self.command = command
        self.ports = ports
        self.system = system
    }

    public static let live = ResourceProbe(
        parents: { ProcessTree.currentParents() }, footprintMB: { SystemResources.footprintMB(of: $0) },
        name: { ProcessInspector.name(of: $0) }, command: { ProcessInspector.command(of: $0) },
        ports: { ProcessInspector.listeningPorts(of: $0) }, system: { SystemResources.memory() })
}

public struct ResourceReading: Sendable {
    public let parents: [pid_t: pid_t]
    public let memory: [pid_t: Double]
    public let counts: [pid_t: Int]
    public let children: [pid_t: [ProcessNode]]
    public let system: SystemResources.Memory
    public let appMB: Double

    public static func sample(_ roots: [pid_t], app: pid_t = getpid(), details: Bool,
                              probe: ResourceProbe = .live) -> ResourceReading {
        let parents = probe.parents()
        var measured: [pid_t: Double] = [:]
        func footprint(_ pid: pid_t) -> Double {
            if let known = measured[pid] { return known }
            let value = probe.footprintMB(pid)
            measured[pid] = value
            return value
        }
        var memory: [pid_t: Double] = [:]
        var counts: [pid_t: Int] = [:]
        var children: [pid_t: [ProcessNode]] = [:]
        for root in roots where root > 0 {
            let tree = ProcessTree.descendants(of: root, parents: parents)
            counts[root] = tree.count
            memory[root] = tree.reduce(0) { $0 + footprint($1) }
            children[root] = tree.dropFirst().map { pid in
                ProcessNode(pid: pid, parentPID: parents[pid] ?? root, name: probe.name(pid),
                            command: details ? probe.command(pid) : "", memoryMB: footprint(pid),
                            ports: details ? probe.ports(pid) : [])
            }
        }
        return ResourceReading(parents: parents, memory: memory, counts: counts, children: children,
                               system: probe.system(), appMB: footprint(app))
    }
}
