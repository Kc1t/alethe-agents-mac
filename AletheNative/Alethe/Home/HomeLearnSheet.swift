import AletheDesign
import AletheModel
import SwiftUI

struct HomeLearnSheet: View {
    static let newsPage = 4
    private static let pages = newsPage + 1
    @Binding var page: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme
    private let release = BundledRelease.current
    private struct Lesson {
        let tab: String
        let title: String
        let detail: String
    }
    private let lessons = [
        Lesson(tab: "home.learn.ask", title: "home.learn.ask.title", detail: "home.learn.ask.detail"),
        Lesson(tab: "home.learn.follow", title: "home.learn.follow.title", detail: "home.learn.follow.detail"),
        Lesson(tab: "home.learn.parallel", title: "home.learn.parallel.title", detail: "home.learn.parallel.detail"),
        Lesson(tab: "home.learn.arrange", title: "home.learn.arrange.title", detail: "home.learn.arrange.detail"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.size(20)) {
            HStack {
                Text("home.learn.title").font(metrics.font(size: 16, weight: .semibold))
                Spacer()
                HomeSheetClose()
            }
            HStack(alignment: .top, spacing: metrics.size(22)) {
                VStack(alignment: .leading, spacing: metrics.size(4)) {
                    ForEach(0..<Self.pages, id: \.self) { index in
                        Button { page = index } label: {
                            Group {
                                if index < lessons.count { Text(LocalizedStringKey(lessons[index].tab)) } else {
                                    Text(verbatim: String(format: String(localized: "home.learn.new"), release.version))
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(metrics.size(12))
                                .background(page == index ? theme[.bgElevated] : .clear,
                                            in: RoundedRectangle(cornerRadius: metrics.size(6)))
                        }.buttonStyle(.plain)
                    }
                }.frame(width: metrics.size(200))
                VStack(alignment: .leading, spacing: metrics.size(14)) {
                    if page < lessons.count {
                        HomeLessonDrawing(page: page).frame(height: metrics.size(166))
                        Text(LocalizedStringKey(lessons[page].title))
                            .font(metrics.font(size: 18, weight: .semibold))
                        Text(LocalizedStringKey(lessons[page].detail))
                            .foregroundStyle(theme[.fgMuted]).fixedSize(horizontal: false, vertical: true)
                    } else { news }
                    Spacer(minLength: metrics.size(24))
                    HStack {
                        if page == Self.newsPage {
                            Button("home.learn.allVersions", action: openAllVersions).buttonStyle(.plain)
                                .foregroundStyle(theme[.fgMuted])
                        } else {
                            Text(verbatim: String(format: String(localized: "home.learn.page"), page + 1, Self.pages))
                                .foregroundStyle(theme[.fgFaint])
                        }
                        Spacer()
                        Button(page == Self.newsPage ? "home.learn.done" : "home.learn.next") {
                            if page == Self.newsPage { dismiss() } else { page += 1 }
                        }.buttonStyle(AletheButtonStyle(.primary)).keyboardShortcut(.defaultAction)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(metrics.font(size: 13)).padding(metrics.size(22))
        .frame(width: metrics.size(720), height: metrics.size(460))
        .onKeyPress(.leftArrow) { page = max(0, page - 1); return .handled }
        .onKeyPress(.rightArrow) { page = min(Self.newsPage, page + 1); return .handled }
    }

    private var news: some View {
        VStack(alignment: .leading, spacing: metrics.size(16)) {
            ForEach(Array(HomeNews.items(highlights: release.highlights, notes: release.notes).enumerated()),
                    id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: metrics.size(4)) {
                    Text(LocalizedStringKey(item.title)).font(metrics.font(size: 14, weight: .medium))
                    if let detail = item.detail {
                        Text(LocalizedStringKey(detail)).foregroundStyle(theme[.fgMuted])
                    }
                }
            }
        }
    }

    private func openAllVersions() {
        dismiss()
        NotificationCenter.default.post(name: .aletheOpenTitleBarNews, object: nil)
    }
}
