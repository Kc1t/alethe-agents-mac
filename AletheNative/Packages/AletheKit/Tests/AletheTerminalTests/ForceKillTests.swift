@testable import AletheTerminal
import Darwin
import Foundation
import Testing

@Suite(.timeLimit(.minutes(1))) struct ForceKillTests {
    private let ctrlC = Data([0x03])
    private let start = ContinuousClock.now

    private func press(_ offsets: [Int], typing: [Int: String] = [:]) -> [InterruptAction] {
        var streak = InterruptStreak()
        return offsets.map { offset in
            let input = typing[offset].map { Data($0.utf8) } ?? ctrlC
            return streak.register(input, at: start + .milliseconds(offset))
        }
    }

    @Test func aDoubleInterruptOnlyInterruptsAndShowsTheHint() {
        #expect(press([0, 200]) == [.forward, .hint])
    }

    @Test func theThirdInterruptWithinTheWindowOfTheFirstKills() {
        #expect(press([0, 200, 2000]) == [.forward, .hint, .kill])
    }

    @Test func aLateThirdInterruptStartsOver() {
        #expect(press([0, 200, 2001]) == [.forward, .hint, .forward])
        #expect(press([0, 2001, 2100]) == [.forward, .forward, .hint])
    }

    @Test func aKillStartsANewStreak() {
        #expect(press([0, 100, 200, 300]) == [.forward, .hint, .kill, .forward])
    }

    @Test func otherKeysAreForwardedWithoutBreakingTheStreak() {
        #expect(press([0, 100, 200, 300], typing: [100: "x"]) == [.forward, .forward, .hint, .kill])
    }

    @Test func theGateKillsOnceAndThenForwardsEverything() {
        var gate = InterruptGate()
        let actions = [0, 100, 200, 300].map { gate.register(ctrlC, at: start + .milliseconds($0)) }
        #expect(actions == [.forward, .hint, .kill, .forward])
        #expect(gate.triggered)
        let retriggered = gate.trigger()
        #expect(!retriggered)
        var other = InterruptGate()
        let firstTrigger = other.trigger()
        #expect(firstTrigger)
        let afterTrigger = other.register(ctrlC, at: start)
        #expect(afterTrigger == .forward)
    }

    @Test func recognizesKittyKeyboardInterrupts() {
        #expect(InterruptStreak.isInterrupt(Data("\u{1b}[99;5u".utf8)))
        #expect(InterruptStreak.isInterrupt(Data("\u{1b}[99;5:1u".utf8)))
        #expect(!InterruptStreak.isInterrupt(Data("\u{1b}[99;5:3u".utf8)), "a key release is not a press")
        #expect(!InterruptStreak.isInterrupt(Data("c".utf8)))
        #expect(!InterruptStreak.isInterrupt(Data([0x03, 0x03])), "pasted bytes are not a keypress")
    }

    @Test func descendantsFollowTheWholeTree() {
        let parents: [pid_t: pid_t] = [10: 1, 11: 10, 12: 10, 13: 11, 20: 1, 1: 1]
        #expect(ProcessTree.descendants(of: 10, parents: parents) == [10, 11, 12, 13])
        #expect(ProcessTree.descendants(of: 99, parents: parents) == [99])
    }

    @Test func killReachesAChildInItsOwnProcessGroup() throws {
        let process = try PTYProcess(PTYLaunch(
            executable: "/bin/sh", arguments: ["sh", "-c", "perl -e 'setpgrp(0,0); sleep 30' & wait"],
            environment: ["PATH": "/usr/bin:/bin"], workingDirectory: nil, size: PTYSize(columns: 80, rows: 24)))
        process.start()
        var child: pid_t?
        for _ in 0..<50 where child == nil {
            child = ProcessTree.descendants(of: process.pid, parents: ProcessTree.currentParents()).dropFirst().first
            usleep(100_000)
        }
        let pid = try #require(child)
        ProcessTree.kill(process.pid)
        var alive = true
        for _ in 0..<50 where alive {
            alive = Darwin.kill(pid, 0) == 0
            usleep(100_000)
        }
        #expect(!alive)
    }
}
