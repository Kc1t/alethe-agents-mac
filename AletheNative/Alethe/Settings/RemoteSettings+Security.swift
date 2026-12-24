import AletheDesign
import AletheModel
import AletheRemote
import Foundation
import SwiftUI

extension RemoteSettings {
    static let sessionOptions = [900, 3600, 86400]
    static var tailscaleDownload: URL {
        guard let url = URL(string: "https://tailscale.com/download") else {
            preconditionFailure("Invalid Tailscale download URL")
        }
        return url
    }

    var securitySection: some View {
        Section {
            if metrics.isWebInterface {
                WebSelectRow(title: "settings.remote.maxDevices", detail: "settings.remote.maxDevices.help",
                             selection: Binding(get: { remote.maxDevices },
                                                set: { value in update { $0.maxDevices = value } }),
                             options: Array(RemotePreferences.maxDevicesRange), triggerWidth: nil,
                             titleSize: 12, titleWeight: .medium, detailSize: 10.5, spacing: 14) { "\($0)" }
                    .accessibilityIdentifier("settings.remote.maxDevices")
                .settingsRowSurface(.option)
                WebSelectRow(title: "settings.remote.expiry", detail: "settings.remote.expiry.help",
                             selection: Binding(get: { remote.sessionExpirySecs }, set: { value in update {
                                 $0.sessionExpirySecs = value
                             } }),
                             options: Self.expiryOptions(including: remote.sessionExpirySecs), triggerWidth: nil,
                             titleSize: 12, titleWeight: .medium, detailSize: 10.5, spacing: 14) {
                    Self.expiryLabel($0)
                }
                    .accessibilityIdentifier("settings.remote.expiry")
                .settingsRowSurface(.option)
            } else {
            Picker(selection: Binding(get: { remote.maxDevices }, set: { value in update { $0.maxDevices = value } })) {
                ForEach(Array(RemotePreferences.maxDevicesRange), id: \.self) { count in
                    Text(verbatim: "\(count)").tag(count)
                }
            } label: {
                Text("settings.remote.maxDevices")
                Text("settings.remote.maxDevices.help")
            }
            .accessibilityIdentifier("settings.remote.maxDevices")
            Picker(selection: Binding(get: { remote.sessionExpirySecs }, set: { value in
                update { $0.sessionExpirySecs = value }
            })) {
                ForEach(Self.expiryOptions(including: remote.sessionExpirySecs), id: \.self) { seconds in
                    Text(verbatim: Self.expiryLabel(seconds)).tag(seconds)
                }
            } label: {
                Text("settings.remote.expiry")
                Text("settings.remote.expiry.help")
            }
            .accessibilityIdentifier("settings.remote.expiry")
            }
            if metrics.isWebInterface {
                WebSelectRow(title: "settings.remote.readOnly", detail: "settings.remote.readOnly.help",
                             selection: Binding(get: { remote.readOnly },
                                                set: { value in update { $0.readOnly = value } }),
                             options: [true, false], triggerWidth: nil, titleSize: 12, titleWeight: .medium,
                             detailSize: 10.5, spacing: 14) {
                    String(localized: $0 ? "settings.remote.readOnly.on" : "settings.remote.readOnly.off")
                }
                .accessibilityIdentifier("settings.remote.readOnly")
                .settingsRowSurface(.option)
                WebSelectRow(title: "settings.remote.shellInput", detail: "settings.remote.shellInput.help",
                             selection: Binding(get: { remote.allowShellInput },
                                                set: { value in update { $0.allowShellInput = value } }),
                             options: [false, true], triggerWidth: nil, titleSize: 12, titleWeight: .medium,
                             detailSize: 10.5, spacing: 14) {
                    String(localized: $0 ? "settings.remote.shellInput.on" : "settings.remote.shellInput.off")
                }
                .disabled(remote.readOnly)
                .accessibilityIdentifier("settings.remote.shellInput")
                .settingsRowSurface(.option)
            } else {
            Toggle(isOn: Binding(get: { remote.readOnly }, set: { value in update { $0.readOnly = value } })) {
                Text("settings.remote.readOnly")
                Text("settings.remote.readOnly.help")
            }
            .accessibilityIdentifier("settings.remote.readOnly")
            Toggle(isOn: Binding(get: { remote.allowShellInput }, set: { value in
                update { $0.allowShellInput = value }
            })) {
                Text("settings.remote.shellInput")
                Text("settings.remote.shellInput.help")
            }
            .disabled(remote.readOnly)
            .accessibilityIdentifier("settings.remote.shellInput")
            }
        } header: {
            Text("settings.remote.security")
        } footer: {
            Text(remote.useTailscale ? "settings.remote.securityNoteTailscale" : "settings.remote.securityNote")
                .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.footnote)))
                .foregroundStyle(theme[.textSecondary])
        }
    }

    var devicesSection: some View {
        let devices = info?.devices ?? []
        return Section {
            if devices.isEmpty {
                Text("settings.remote.devices.none")
                    .foregroundStyle(theme[.textSecondary])
                    .accessibilityIdentifier("settings.remote.devices.none")
            }
            ForEach(devices) { device in
                LabeledContent {
                    HStack {
                        Button(revealed.contains(device.id) ? LocalizedStringKey("settings.remote.devices.hideAddress")
                               : "settings.remote.devices.showAddress") {
                            if revealed.remove(device.id) == nil { revealed.insert(device.id) }
                        }
                        .accessibilityIdentifier("settings.remote.device.reveal")
                        Button("settings.remote.revoke", role: .destructive) { revoking = device }
                            .accessibilityIdentifier("settings.remote.device.revoke")
                    }
                } label: {
                    Text(verbatim: device.name)
                    Text(verbatim: detail(of: device))
                }
                .accessibilityIdentifier("settings.remote.device")
                .settingsRowSurface(.remote)
            }
            if !devices.isEmpty {
                Button("settings.remote.revokeAll", role: .destructive) { confirmRevokeAll = true }
                    .accessibilityIdentifier("settings.remote.revokeAll")
            }
        } header: {
            Text("settings.remote.devices")
        } footer: {
            Text("settings.remote.devices.help")
                .font((metrics.isWebInterface ? metrics.font(size: 10) : metrics.font(.footnote)))
                .foregroundStyle(theme[.textSecondary])
        }
    }

    var pairingSection: some View {
        let open = info?.pairingOpen == true
        return Section {
            LabeledContent {
                HStack {
                    if open {
                        Button("settings.remote.pairing.close") { controller.closePairing() }
                            .accessibilityIdentifier("settings.remote.pairing.close")
                    }
                    Button("settings.remote.pairing.pair", action: pairDevice)
                        .accessibilityIdentifier("settings.remote.pairing.pair")
                }
            } label: {
                Text(open ? "settings.remote.pairing.open" : "settings.remote.pairing.closed")
                Text(verbatim: open
                     ? String(format: String(localized: "settings.remote.pairing.countdown"),
                              info?.pairingExpiresIn ?? 0)
                     : String(localized: "settings.remote.pairing.closedHint"))
            }
            .accessibilityIdentifier("settings.remote.pairing")
            .settingsRowSurface(.remote)
        } header: {
            Text("settings.remote.pairing")
        }
    }
}
