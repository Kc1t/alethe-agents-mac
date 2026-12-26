import AletheDesign
import AppKit
import SwiftUI
import WebKit

struct TutorialVideo: Identifiable, Sendable {
    let id: String
    let title: String
    let author: String
    let portuguese: Bool
    var start: Int?
    let summary: LocalizedStringResource

    static let channel = "https://www.youtube.com/@kc_1t"

    static let all = [
        TutorialVideo(id: "8jvrucR7QCU", title: "Stop Using One AI Agent at a Time: Orchestrate AI Agents",
                      author: "Kauã Miguel - Dev", portuguese: true, start: 54,
                      summary: "tutorials.summaryOrchestrate"),
        TutorialVideo(id: "ujW-e6w3NQA", title: "How to Orchestrate AI Agents with a FREE Skill",
                      author: "Kauã Miguel - Dev", portuguese: true, summary: "tutorials.summarySkill"),
        TutorialVideo(id: "reUN7CkMbgM", title: "A Day in the Life of a Software Developer — Devlog 1",
                      author: "Guilherme Dev", portuguese: true, start: 100, summary: "tutorials.summaryDevlog"),
    ]

    var watchURL: String { "https://www.youtube.com/watch?v=\(id)" + (start.map { "&t=\($0)s" } ?? "") }
    var embedURL: String {
        "https://www.youtube-nocookie.com/embed/\(id)?autoplay=1&rel=0" + (start.map { "&start=\($0)" } ?? "")
    }
    var thumbnail: URL? { URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") }
}

struct TutorialsSection: View {
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    @State private var playing: String?

    var body: some View {
        Section {
            ForEach(TutorialVideo.all) { video in card(video) }
            HStack(spacing: metrics.size(8)) {
                Text("tutorials.embedHint").font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                Spacer(minLength: 0)
                Button { AboutLinks.open(TutorialVideo.channel) } label: {
                    Label("tutorials.channel", systemImage: "play.rectangle")
                }
            }
            .settingsRowSurface(.toolbar)
        } header: { Text("tutorials.videosTitle") }
          footer: { Text("tutorials.videosDesc") }
    }

    private func card(_ video: TutorialVideo) -> some View {
        HStack(alignment: .top, spacing: metrics.size(12)) {
            player(video)
                .frame(width: metrics.size(playing == video.id ? 320 : 160),
                       height: metrics.size(playing == video.id ? 180 : 90))
                .clipShape(RoundedRectangle(cornerRadius: metrics.radius(.md)))
            VStack(alignment: .leading, spacing: metrics.size(4)) {
                Text(verbatim: video.title).font(metrics.font(size: 13, weight: .semibold)).foregroundStyle(theme[.fg])
                Text(verbatim: video.author + " · " + String(localized: language(of: video)))
                    .font(metrics.font(size: 11)).foregroundStyle(theme[.fgMuted])
                Text(video.summary).font(metrics.font(size: 12)).foregroundStyle(theme[.fg])
                Button { AboutLinks.open(video.watchURL) } label: {
                    Label("tutorials.openYoutube", systemImage: "arrow.up.right")
                }
            }
        }
        .settingsRowSurface(.standalone)
        .accessibilityIdentifier("tutorials.\(video.id)")
    }

    private func language(of video: TutorialVideo) -> LocalizedStringResource {
        video.portuguese ? "tutorials.language.ptBR" : "tutorials.language.en"
    }

    @ViewBuilder private func player(_ video: TutorialVideo) -> some View {
        if playing == video.id, let url = URL(string: video.embedURL) {
            TutorialPlayer(url: url)
        } else {
            Button { playing = video.id } label: {
                ZStack {
                    AsyncImage(url: video.thumbnail) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        theme[.bgSunken]
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .contentShape(Rectangle())
                    Image(systemName: "play.fill").font(metrics.font(size: 18)).foregroundStyle(.white)
                        .padding(metrics.size(10)).background(.black.opacity(0.55), in: Circle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: format("tutorials.play", video.title)))
        }
    }
}

private struct TutorialPlayer: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        let page = "<html><body style=\"margin:0;background:#000\"><iframe src=\"\(url.absoluteString)\" "
            + "style=\"border:0;width:100%;height:100vh\" allow=\"autoplay; encrypted-media; picture-in-picture; "
            + "fullscreen\" referrerpolicy=\"strict-origin-when-cross-origin\" allowfullscreen></iframe></body></html>"
        view.loadHTMLString(page, baseURL: URL(string: AboutLinks.repository))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}
}
