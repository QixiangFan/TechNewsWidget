import Foundation

/// Decides which stories belong in the AI category (`NewsCategory.ai`), by the words in their titles
/// (see `TopicMatcher`). No AI is involved.
enum AITopic {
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

    private static let matcher = TopicMatcher(words: words)

    static func covers(_ item: NewsItem) -> Bool {
        matcher.covers(item)
    }
}
