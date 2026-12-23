import Foundation

/// Decides which stories belong in the AI category (`NewsCategory.ai`), by the words in their titles. No AI is involved.
enum AITopic {
    /// Matched like muted words (see `NewsItem.mentions(anyOf:)`): whole words in English, anywhere in Chinese.
    /// "AI" alone doesn't find "OpenAI", so names are listed too. Names that mean something else as often, such
    /// as "Cursor" or "Agent", are left out.
    static let words = [
        "AI", "A.I.", "AGI", "AIGC", "LLM", "GPT", "ChatGPT", "chatbot", "agentic", "vibe coding",
        "coding agent", "agent skills", "computer-use",
        "artificial intelligence", "machine learning", "deep learning", "neural network", "language model",
        "OpenAI", "Codex", "Sora", "Anthropic", "Claude", "Gemini", "DeepMind", "Copilot", "xAI", "Grok",
        "Mistral", "Llama", "Ollama", "Perplexity", "Midjourney", "Hugging Face", "HuggingFace",
        "DeepSeek", "Qwen", "Kimi", "MiniMax", "GLM",
        "人工智能", "大模型", "语言模型", "智能体", "具身智能", "机器学习", "深度学习", "神经网络", "生成式", "聊天机器人",
        "深度求索", "豆包", "千问", "文心一言", "智谱", "月之暗面", "混元", "可灵",
    ]

    private static let expression = try! NSRegularExpression(
        pattern: words.compactMap(NewsItem.pattern(for:)).joined(separator: "|"))

    /// Sources whose summary counts as well as the title: a GitHub title is only the repository's name, and
    /// 量子位 writes about AI but often doesn't say so in the title. Elsewhere a summary may mention AI in passing.
    private static let sourceIDsMatchedBySummary: Set<String> = ["github", "qbitai"]

    static func covers(_ item: NewsItem) -> Bool {
        let summary = sourceIDsMatchedBySummary.contains(item.sourceID) ? item.summary : nil
        let text = [item.title, summary].compactMap { $0 }.joined(separator: "\n").foldedForMatching
        return expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
