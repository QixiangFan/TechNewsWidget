import Foundation
import Testing
@testable import NewsKit

/// Titles are from the real feeds.
@Suite struct AITopicTests {
    private func covers(_ title: String, _ sourceID: String = "ithome", summary: String? = nil) -> Bool {
        NewsCategory.ai.includes(NewsItem(title: title, url: URL(string: "https://example.com/a")!, sourceID: sourceID,
                                          summary: summary))
    }

    @Test(arguments: [
        "Claude is refusing to do a ton of math now", "OpenAI wants partners for GPT-Ada, a powerful unreleased AI model",
        "智谱开源 GLM-5.4 AI 模型，总参数 754B", "从拆掉减速器到争夺大模型供应链，本末科技在押注什么？", "地平线苏治中：如何做好端侧具身智能",
    ])
    func findsStoriesAboutAI(_ title: String) {
        #expect(covers(title))
    }

    @Test(arguments: [
        "SpaceX recovered Starship and its booster together for the first time", "小米推出米家高速水离子吹风机 2，预售 269 元",
        "What the Air Force said about Taiwan",
    ])
    func leavesOutOtherStories(_ title: String) {
        #expect(!covers(title))
    }

    @Test func readsTheSummaryOnlyWhereTitlesSayTooLittle() {
        let summary = "AI agent toolkit: unified LLM API"
        #expect(covers("earendil-works/pi", "github", summary: summary))
        #expect(covers("李开复被问到「大睡理论」", "qbitai", summary: "李开复2027最新AI认知分享。"))
        #expect(!covers("We found the crypto wallets", "ars", summary: "Artificial intelligence detected patterns"))
    }

    @Test func picksFromEverySourceWhileOtherCategoriesKeepEverything() {
        #expect(NewsSource.sources(for: .ai) == NewsSource.all)
        let story = NewsItem(title: "Slate starts truck production", url: URL(string: "https://example.com/a")!, sourceID: "ars")
        #expect(NewsCategory.allCases.filter { $0.includes(story) } == [.all, .chinese, .english, .hackerNews, .github])
    }
}
