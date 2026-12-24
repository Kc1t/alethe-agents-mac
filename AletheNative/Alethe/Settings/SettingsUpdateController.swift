import AletheFoundation
import AppKit
import Foundation
import Observation

@MainActor @Observable
final class SettingsUpdateController {
    enum Phase { case idle, checking, current, available, downloading, ready, failed }
    private(set) var phase = Phase.idle
    private(set) var version = ""
    private(set) var notes = ""
    private(set) var error = ""
    private var asset: URL?
    private var installer: URL?

    func check() async {
        guard phase != .checking, phase != .downloading else { return }
        phase = .checking
        error = ""
        do {
            let releases = try await NativeReleaseFeed.load()
            let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            guard NativeVersion(installed) != nil else { throw NativeReleaseFeed.InvalidResponse() }
            guard let latest = NativeReleaseFeed.update(from: installed, in: releases) else {
                phase = .current
                return
            }
            asset = latest.installer
            version = latest.tag
            notes = latest.notes
            phase = .available
        } catch {
            fail(error)
        }
    }

    func download() async {
        guard phase != .downloading, let asset else { return }
        phase = .downloading
        error = ""
        do {
            let (temporary, response) = try await URLSession.shared.download(from: asset)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw NativeReleaseFeed.InvalidResponse() }
            let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appending(path: "com.kc1t.alethe/Updates", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appending(path: "Alethe-\(UUID().uuidString).dmg")
            try FileManager.default.moveItem(at: temporary, to: destination)
            installer = destination
            phase = .ready
        } catch {
            fail(error)
        }
    }

    func openInstaller() {
        guard let installer else { return }
        if !NSWorkspace.shared.open(installer) { fail(NativeReleaseFeed.InvalidResponse()) }
    }

    private func fail(_ failure: any Error) {
        error = failure is NativeReleaseFeed.InvalidResponse
            ? String(localized: "settings.updates.failed") : failure.localizedDescription
        phase = .failed
    }
}
