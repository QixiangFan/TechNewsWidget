import Foundation
import Testing
@testable import NewsKit

@Suite struct NewsTopicTests {
    private let nintendo = NewsTopic(id: "topic.1", name: "Nintendo", words: ["Nintendo", "Switch", "任天堂"], color: 1, symbol: "gamecontroller")

    private func story(_ title: String, _ sourceID: String = "verge", summary: String? = nil) -> NewsItem {
        NewsItem(title: title, url: URL(string: "https://example.com/a")!, sourceID: sourceID, summary: summary)
    }

    @Test func survivesBeingStored() {
        #expect(NewsTopic.decode(NewsTopic.encode([nintendo])) == [nintendo])
        #expect(NewsTopic.encode([]) == "")
        #expect(NewsTopic.decode("").isEmpty)
        #expect(NewsTopic.decode("not JSON").isEmpty)
    }

    @Test func findsItsStoriesInEverySource() {
        let section = NewsSection.topic(nintendo)
        #expect(section.sources == NewsSource.all)
        let includes = section.includes
        #expect(includes(story("Pikmin 4 is one of Nintendo’s best Switch games")))
        #expect(includes(story("任天堂公布新作", "ithome")))
        #expect(!includes(story("Switching banks is easy now")))
        #expect(!includes(story("A new game", summary: "Out on Switch")))
        #expect(includes(story("a/emulator", "github", summary: "A Switch emulator")))
    }

    @Test func findsNothingWithoutWords() {
        let includes = NewsSection.topic(NewsTopic(name: "Empty", words: ["", " "])).includes
        #expect(!includes(story("Anything")))
    }

    @Test func sectionsKeepTheirIDs() {
        var renamed = nintendo
        renamed.name = "Games"
        #expect(NewsSection.topic(renamed).id == NewsSection.topic(nintendo).id)
        // The widgets' page positions are stored under these.
        #expect(NewsSection.category(.hackerNews).id == "hackerNews")
        #expect(NewsTopic(name: "A", words: []).id != NewsTopic(name: "A", words: []).id)
    }

    @Test func newTopicsGetAFreeColor() {
        #expect(NewsTopic.freeColor(besides: [], of: 5) == 0)
        #expect(NewsTopic.freeColor(besides: [NewsTopic(name: "A", words: [], color: 0), nintendo], of: 5) == 2)
        #expect((0..<5).contains(NewsTopic.freeColor(besides: (0..<5).map { NewsTopic(name: "A", words: [], color: $0) }, of: 5)))
    }
}
