import AletheAgents
import AletheDesign
import AletheModel
import SwiftUI

struct HomeCompactHome: View {
    let workspace: WorkspaceModel
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var stage = HomeStage()
    @State private var lastKey = Date.distantPast
    @State private var typing = false
    @State private var scan = 0
    @State private var installedKinds: [AgentKind]?

    private var needsAgent: Bool { installedKinds?.isEmpty == true && workspace.document.projects.isEmpty }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: metrics.size(26)) {
                    VStack(spacing: metrics.size(26)) {
                        HomeHero(streak: 0, availableWidth: min(metrics.size(620),
                                                             geometry.size.width - metrics.size(56)))
                        VStack(spacing: 0) {
                            QuickLaunch(workspace: workspace, compactToolbar: geometry.size.width < metrics.size(620),
                                        placeholder: needsAgent ? "home.quick.install" : "home.quick.placeholder") {
                                lastKey = Date()
                                typing = true
                            }
                                .disabled(needsAgent)
                                .overlay(alignment: .topTrailing) {
                                    HomeAlethe(workspace: workspace, typing: typing, needsAgent: needsAgent)
                                        .offset(x: -metrics.size(14), y: -metrics.size(76))
                                }
                        }
                        if needsAgent {
                            HomeAgentSetup {
                                environment.launchers.invalidate()
                                scan += 1
                            }.id(scan)
                        } else {
                            HomeContinue(workspace: workspace, installed: installedKinds ?? [])
                        }
                    }
                    .frame(maxWidth: metrics.size(620))
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(HomeStage.space)) } action: {
                        stage.place(content: $0, scale: metrics.scale)
                    }
                    WebHomeSetup(workspace: workspace).frame(maxWidth: metrics.size(620))
                }
                .padding(.horizontal, metrics.size(28)).padding(.vertical, metrics.size(36))
                .frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height - metrics.size(50)))
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(HomeStage.space)).maxY } action: {
                    stage.place(floor: $0, scale: metrics.scale)
                }
                .background(alignment: .top) {
                    HomeBackdrop(stage: stage)
                        .frame(height: min(metrics.size(780), max(metrics.size(560), geometry.size.height * 0.72)))
                }
                .coordinateSpace(.named(HomeStage.space))
                .onContinuousHover(coordinateSpace: .local) { phase in
                    if case .active(let point) = phase {
                        stage.point(point, scale: metrics.scale)
                    } else { stage.point(nil, scale: metrics.scale) }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { HomeCompactFooter(installed: installedKinds ?? []) }
            .background(theme[.bg])
        }
        .task(id: scan) { installedKinds = HomeAgentAvailability.installed(environment) }
        .task(id: lastKey) {
            guard typing else { return }
            do { try await Task.sleep(for: .seconds(3)); typing = false } catch is CancellationError {
            } catch { typing = false }
        }
        .accessibilityIdentifier("home")
    }
}
