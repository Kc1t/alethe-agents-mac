import AletheDesign
import AletheOrchestrator
import SwiftUI

struct PlaybooksSettingsSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var model = PlaybooksEditorModel.shared

    var body: some View {
        if metrics.isWebInterface { section }
    }

    private var section: some View {
        Section {
            status.task { await model.open() }
            if let draft = model.draft {
                PlaybooksSpendRow(model: model, draft: draft)
                PlaybooksStepsRow(model: model, draft: draft)
                actions
            }
        } header: { Text("settings.playbooks.title") } footer: { Text("settings.playbooks.description") }
    }

    @ViewBuilder private var status: some View {
        if let failure = model.failure {
            failureView(failure)
        } else if model.draft == nil {
            Text("settings.playbooks.loading").foregroundStyle(theme[.fgMuted])
        } else {
            VStack(alignment: .leading, spacing: metrics.size(4)) {
                Text(model.custom ? "settings.playbooks.sourceCustom" : "settings.playbooks.sourceBundled")
                HStack(spacing: metrics.size(6)) {
                    Text("settings.playbooks.fileLabel").foregroundStyle(theme[.fgMuted])
                    Text(verbatim: model.path).font(metrics.monoFont(size: 10, weight: .regular))
                        .textSelection(.enabled)
                }
            }
            .font(metrics.font(size: 11))
            .settingsRowSurface(.standalone)
        }
    }

    private func failureView(_ failure: String) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(10)) {
            Text(verbatim: String(format: String(localized: "settings.playbooks.loadFailed"), failure))
                .foregroundStyle(theme[.statusStopped])
            if let reset = model.resetFailure {
                Text(verbatim: String(format: String(localized: "settings.playbooks.resetFailed"), reset))
                    .foregroundStyle(theme[.statusStopped])
            }
            if model.confirmingReset {
                Text("settings.playbooks.resetConfirm")
                HStack(spacing: metrics.size(8)) {
                    if model.failedText != nil {
                        Button(model.copied ? "settings.playbooks.copied" : "settings.playbooks.copyCurrent") {
                            model.copyFailedText()
                        }
                    }
                    resetButton
                    Button("settings.playbooks.cancel") { model.confirmingReset = false }.disabled(model.busy)
                }
            } else {
                HStack(spacing: metrics.size(8)) {
                    Button("settings.playbooks.retry") { Task { await model.load() } }
                    Button("settings.playbooks.resetBundled") {
                        model.copied = false
                        model.confirmingReset = true
                    }
                }
            }
        }
        .accessibilityIdentifier("settings.playbooks.failure")
        .settingsRowSurface(.standalone)
    }

    private var resetButton: some View {
        Button("settings.playbooks.resetConfirmButton") { Task { await model.reset(environment.orchestrator) } }
            .disabled(model.busy)
            .accessibilityIdentifier("settings.playbooks.resetConfirm")
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: metrics.size(8)) {
            HStack(spacing: metrics.size(8)) {
                Button(model.busy ? "settings.playbooks.saving" : "settings.playbooks.save") {
                    Task { await model.save(environment.orchestrator) }
                }
                .disabled(!model.isEdited || model.busy)
                .accessibilityIdentifier("settings.playbooks.save")
                Button("settings.playbooks.discard") { model.discard() }.disabled(!model.isEdited || model.busy)
                if model.isEdited {
                    Text("settings.playbooks.edited").font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                } else if let notice = model.notice {
                    Text(LocalizedStringKey(notice)).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                }
                Spacer(minLength: 0)
                if model.confirmingReset {
                    resetButton
                    Button("settings.playbooks.cancel") { model.confirmingReset = false }.disabled(model.busy)
                } else {
                    Button("settings.playbooks.resetBundled") { model.confirmingReset = true }.disabled(model.busy)
                }
            }
            if let failure = model.saveFailure { saveFailureView(failure) }
            if model.confirmingReset {
                Text("settings.playbooks.resetConfirm").font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
            }
            if let reset = model.resetFailure {
                Text(verbatim: String(format: String(localized: "settings.playbooks.resetFailed"), reset))
                    .foregroundStyle(theme[.statusStopped])
            }
        }
        .settingsRowSurface(.standalone)
    }

    private func saveFailureView(_ failure: String) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(2)) {
            Text("settings.playbooks.saveFailed").foregroundStyle(theme[.statusStopped])
            Text(verbatim: failure).font(metrics.font(size: 10)).foregroundStyle(theme[.fgMuted])
                .textSelection(.enabled)
        }
        .accessibilityIdentifier("settings.playbooks.saveFailed")
    }
}
