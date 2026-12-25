import AletheDesign
import AletheModel
import AletheRemote
import AppKit
import SwiftUI

struct RemoteSettings: View {
    @Environment(AppEnvironment.self) var environment
    @Environment(\.theme) var theme
    @Environment(\.metrics) var metrics
    @Environment(\.openWindow) var openWindow
    @Environment(\.dismissWindow) var dismissWindow
    @State var confirmEnable = false
    @State var revoking: RemoteDeviceInfo?
    @State var confirmRevokeAll = false
    @State var revealed: Set<Int> = []
    @State var linkCopied = false

    var controller: RemoteControlController { environment.remoteControl }
    var remote: RemotePreferences { environment.preferences?.document.remoteSettings ?? RemotePreferences() }
    var info: RemoteInfo? { controller.info }
    var tailscaleAvailable: Bool { controller.tailscale?.available == true }

    var body: some View {
        SettingsPageForm {
            if metrics.isWebInterface {
                Section {
                    VStack(alignment: .leading, spacing: metrics.size(8)) {
                        Text("settings.web.reference.remote.tutorialStep1")
                        Text("settings.web.reference.remote.tutorialStep2")
                        Text("settings.web.reference.remote.tutorialStep3")
                        Text("settings.web.reference.remote.tutorialStep4")
                        Text("settings.web.reference.remote.tutorialStep5")
                    }
                } header: { Text("settings.web.reference.remote.tutorialTitle") }
                  footer: { Text("settings.web.reference.remote.tutorialDesc") }
            }
            serviceSection
            reachSection
            if controller.isEnabled { pairingSection }
            securitySection
            devicesSection
        }
        .formStyle(.grouped)
        .accessibilityIdentifier("settings.remote")
        .task { await poll() }
        .webConfirm(isPresented: $confirmEnable,
            message: String(localized: remote.useTailscale ? "settings.remote.enable.warningTailscale" : "settings.remote.enable.warning"),
                title: String(localized: "settings.remote.enable.confirm"),
                    confirmTitle: String(localized: "settings.remote.enable.turnOn")) { controller.setEnabled(true) }
        .confirmationDialog("settings.remote.enable.confirm", isPresented: Binding(get: {
            !metrics.isWebInterface && confirmEnable }, set: { confirmEnable = $0 }), titleVisibility: .visible) {
            Button("settings.remote.enable.turnOn") { controller.setEnabled(true) }
                .accessibilityIdentifier("settings.remote.enable.turnOn")
            Button("editor.cancel", role: .cancel) {}
        } message: {
            Text(remote.useTailscale ? "settings.remote.enable.warningTailscale" : "settings.remote.enable.warning")
        }
        .webConfirm(isPresented: webRevoking, message: String(localized: "settings.remote.revoke.detail"), title: revokeTitle,
                    confirmTitle: String(localized: "settings.remote.revoke"), destructive: true) {
            if let device = revoking { controller.revoke(deviceID: device.id) }
        }
        .confirmationDialog(Text(verbatim: revokeTitle), isPresented: presentedNative($revoking), titleVisibility: .visible,
                            presenting: revoking) { device in
            Button("settings.remote.revoke", role: .destructive) { controller.revoke(deviceID: device.id) }
                .accessibilityIdentifier("settings.remote.revoke.confirm")
            Button("editor.cancel", role: .cancel) {}
        } message: { _ in
            Text("settings.remote.revoke.detail")
        }
        .webConfirm(isPresented: $confirmRevokeAll, message: String(localized: "settings.remote.revokeAll.detail"),
            title: String(localized: "settings.remote.revokeAll.confirm"),
                    confirmTitle: String(localized: "settings.remote.revokeAll"), destructive: true) { controller.revokeAll() }
        .confirmationDialog("settings.remote.revokeAll.confirm", isPresented: Binding(get: {
            !metrics.isWebInterface && confirmRevokeAll }, set: { confirmRevokeAll = $0 }), titleVisibility: .visible) {
            Button("settings.remote.revokeAll", role: .destructive) { controller.revokeAll() }
                .accessibilityIdentifier("settings.remote.revokeAll.confirm")
            Button("editor.cancel", role: .cancel) {}
        } message: {
            Text("settings.remote.revokeAll.detail")
        }
    }

    var serviceSection: some View {
        Section {
            Toggle(isOn: Binding(get: { controller.isEnabled }, set: setEnabled)) {
                Text("settings.remote.enabled")
                Text(verbatim: statusLine)
            }
            .accessibilityIdentifier("settings.remote.enabled")
                .settingsRowSurface(.remote)
            #if DEBUG
            if UserDefaults.standard.string(forKey: "AletheDataRoot") != nil {
                Text(verbatim: probe)
                    .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.caption)))
                    .foregroundStyle(theme[.textTertiary])
                    .accessibilityIdentifier("settings.remote.probe")
            }
            #endif
        } header: {
            Text(metrics.isWebInterface ? "settings.web.reference.remote.settingsStatusTitle" : "settings.remote.service")
        } footer: {
            VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                Text("settings.remote.startupNote")
                Text("settings.remote.sharingNote")
            }
            .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.footnote)))
            .foregroundStyle(theme[.textSecondary])
        }
    }

    var reachSection: some View {
        Section {
            if metrics.isWebInterface {
                WebSelectRow(title: "settings.web.reference.remote.reachTitle", selection: Binding(get: {
                    remote.useTailscale }, set: { tailscale in update { $0.useTailscale = tailscale } }),
                             options: tailscaleAvailable || remote.useTailscale ? [false, true] : [false],
                             triggerWidth: nil, titleSize: 11, titleToken: .fgMuted, spacing: 10) {
                    $0 ? String(localized: "settings.remote.reach.tailscale") : String(localized: "settings.remote.reach.lan")
                }
                .accessibilityIdentifier("settings.remote.reach")
                .settingsRowSurface(.option)
            } else {
            Picker(selection: Binding(get: { remote.useTailscale }, set: { tailscale in update { $0.useTailscale = tailscale } })) {
                Text("settings.remote.reach.lan").tag(false)
                Text("settings.remote.reach.tailscale").tag(true)
                    .disabled(!tailscaleAvailable && !remote.useTailscale)
            } label: {
                Text(metrics.isWebInterface ? "settings.web.reference.remote.reachTitle" : "settings.remote.reach")
                Text("settings.remote.reach.help")
            }
            .accessibilityIdentifier("settings.remote.reach")
            }
            if tailscaleAvailable {
                Text("settings.remote.reach.tailscaleHint")
                    .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.footnote)))
                    .foregroundStyle(theme[.textSecondary])
            } else {
                VStack(alignment: .leading, spacing: metrics.space(.xs)) {
                    Text(remote.useTailscale ? "settings.remote.reach.tailscaleMissingChosen" : "settings.remote.reach.tailscaleMissing")
                        .foregroundStyle(theme[remote.useTailscale ? .statusStopped : .textSecondary])
                    HStack(spacing: metrics.space(.s)) {
                        Link(destination: Self.tailscaleDownload) {
                            Text(verbatim: Self.tailscaleDownload.absoluteString)
                        }
                        .accessibilityIdentifier("settings.remote.reach.download")
                        Button(linkCopied ? LocalizedStringKey("settings.remote.reach.copied") : "settings.remote.reach.copyLink") {
                            copyDownloadLink()
                        }
                        .accessibilityIdentifier("settings.remote.reach.copyLink")
                    }
                }
                .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.footnote)))
                .accessibilityIdentifier("settings.remote.reach.unavailable")
            }
        } header: {
            Text("settings.remote.reach.title")
        }
    }

    var statusLine: String {
        guard controller.isEnabled else { return String(localized: "settings.remote.status.off") }
        if let url = info?.httpURL, (info?.connectedDevices ?? 0) > 0 {
            return String(format: String(localized: "settings.remote.status.onAt"), url)
        }
        return String(localized: "settings.remote.status.on")
    }

    func detail(of device: RemoteDeviceInfo) -> String {
        let address = revealed.contains(device.id) ? device.address : String(localized: "settings.remote.devices.addressHidden")
        let state = device.online ? String(localized: "settings.remote.devices.online") : String(localized: "settings.remote.devices.idle")
        let expiry = String(format: String(localized: "settings.remote.devices.expires"),
                            device.expiresAt.formatted(date: .omitted, time: .shortened))
        return [address, state, expiry].joined(separator: " · ")
    }

    var revokeTitle: String {
        String(format: String(localized: "settings.remote.revoke.confirm"), revoking?.name ?? "")
    }

    static func expiryOptions(including current: Int) -> [Int] {
        sessionOptions.contains(current) ? sessionOptions : (sessionOptions + [current]).sorted()
    }

    static func expiryLabel(_ seconds: Int) -> String {
        if case 900 = seconds {
            return String(localized: "settings.remote.expiry.15m")
        } else if case 3600 = seconds {
            return String(localized: "settings.remote.expiry.1h")
        } else if case 86400 = seconds {
            return String(localized: "settings.remote.expiry.24h")
        } else {
            return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide))
        }
    }

    #if DEBUG
    var probe: String {
        let shared = controller.snapshot().projects.flatMap(\.chats).map(\.name).sorted().joined(separator: ",")
        guard let info else { return "enabled=\(controller.isEnabled) shared=\(shared)" }
        return "enabled=\(info.enabled) readOnly=\(info.readOnly) shell=\(info.allowShellInput) max=\(info.maxDevices) "
            + "expiry=\(info.sessionExpirySecs) reach=\(info.reachMode.rawValue) shared=\(shared)"
    }
    #endif

    func setEnabled(_ enabled: Bool) {
        if enabled { confirmEnable = true } else { controller.setEnabled(false) }
    }

    func update(_ change: @escaping (inout RemotePreferences) -> Void) {
        environment.preferences?.update { preferences in
            var remote = preferences.remoteSettings
            change(&remote)
            preferences.remote = remote
        }
    }

    func pairDevice() {
        controller.openPairing()
        environment.editorRequest = .remotePairing
        openWindow(id: "main")
        dismissWindow()
    }

    func copyDownloadLink() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.tailscaleDownload.absoluteString, forType: .string)
        linkCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            linkCopied = false
        }
    }

    func poll() async {
        var tick = 0
        while !Task.isCancelled {
            if tick % 5 == 0 { controller.refreshTailscale() }
            controller.refresh()
            tick += 1
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func presented<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    func presentedNative<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { !metrics.isWebInterface && value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    var webRevoking: Binding<Bool> { presented($revoking) }
}
