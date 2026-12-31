@testable import AletheModel
import Foundation
import Testing

struct HomePresentationTests {
    @Test func reportEncodesTextAndUsesMacForms() throws {
        let url = try #require(HomeReport.url(text: "a & b? 中文", steps: "", version: "1", fallback: "Unknown"))
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(query.contains(URLQueryItem(name: "what-happened", value: "a & b? 中文")))
        #expect(query.contains(URLQueryItem(name: "os", value: "macOS")))
        #expect(query.contains(URLQueryItem(name: "steps", value: "Unknown")))
    }

    @Test func emptyReportCannotContinueAndLongReportStaysBelowLimit() throws {
        #expect(HomeReport.url(text: " \n", steps: "", version: "1", fallback: "Unknown") == nil)
        let url = try #require(HomeReport.url(text: String(repeating: "😀&", count: 8000),
                                             steps: String(repeating: "中", count: 8000),
                                             version: "1", fallback: "Unknown"))
        #expect(url.absoluteString.count < 6000)
    }
}

struct HomeMoodTests {
    @Test func typingTakesPrecedenceOverWaitingAndNight() {
        #expect(HomeMood.choose(typing: true, installed: false,
                                attention: (true, true), hour: 23) == .look)
    }

    @Test func waitingTakesPrecedenceOverNight() {
        #expect(HomeMood.choose(typing: false, installed: true,
                                attention: (true, false), hour: 23) == .point)
    }

    @Test func nightAndMorningBoundaries() {
        for hour in [22, 23, 0, 5] {
            #expect(HomeMood.choose(typing: false, installed: true,
                                attention: (false, false), hour: hour) == .sleep)
        }
        #expect(HomeMood.choose(typing: false, installed: true,
                                attention: (false, false), hour: 6) == .coffee)
        #expect(HomeMood.choose(typing: false, installed: true,
                                attention: (false, false), hour: 9) == .wave)
    }
}

struct HomeNewsTests {
    @Test func unopenedNewsRequiresAProjectAndChangesWithTheVersion() {
        #expect(HomeNews.isUnopened(version: "2", openedVersion: "1", hasProjects: true))
        #expect(!HomeNews.isUnopened(version: "2", openedVersion: "2", hasProjects: true))
        #expect(!HomeNews.isUnopened(version: "2", openedVersion: "1", hasProjects: false))
    }

    @Test func releasesWithoutHighlightsFallBackToNotesWithoutActions() {
        #expect(HomeNews.items(highlights: [], notes: ["note"]) == [.init(title: "note")])
        #expect(HomeNews.items(highlights: [], notes: []).isEmpty)
        let highlights = (0..<6).map { HomeNews.Highlight(title: String($0), detail: "detail") }
        #expect(HomeNews.items(highlights: highlights, notes: ["note"]).count == 4)
    }
}

struct HomeProjectOrderTests {
    @Test func waitingThenWorkingThenRecentProjects() {
        let idle = HomeProjectOrder.Entry(id: ProjectID.make(), status: .idle, lastUsed: 100)
        let finished = HomeProjectOrder.Entry(id: ProjectID.make(), status: .finished, lastUsed: 50)
        let working = HomeProjectOrder.Entry(id: ProjectID.make(), status: .working, lastUsed: nil)
        let waiting = HomeProjectOrder.Entry(id: ProjectID.make(), status: .waiting, lastUsed: 1)
        #expect(HomeProjectOrder.sorted([idle, finished, working, waiting]) == [waiting, working, idle, finished])
    }

    @Test func unknownTimesKeepInputOrderAndEmptyInputStaysEmpty() {
        let entries = (0..<3).map { _ in HomeProjectOrder.Entry(id: ProjectID.make(), status: .idle, lastUsed: nil) }
        #expect(HomeProjectOrder.sorted(entries) == entries)
        #expect(HomeProjectOrder.sorted([]).isEmpty)
    }
}

struct HomeActivityTests {
    @Test func streakDoesNotSkipInactiveDaysInThePast() {
        #expect(HomeActivity.streak(newestFirst: [false, false, true, true]) == 0)
        #expect(HomeActivity.streak(newestFirst: [false, true, true, false]) == 2)
        #expect(HomeActivity.streak(newestFirst: [true, true, false]) == 2)
        #expect(HomeActivity.streak(newestFirst: []) == 0)
    }
}
