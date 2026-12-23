import Foundation

/// The day's five most important stories, picked once in the morning and then left alone, so there is an end to
/// reach. Which of them were opened is kept here too, because the count matters even while stories aren't dimmed.
public struct DailyDigest: Codable, Equatable, Sendable {
    public static let storyCount = 5
    /// When a new digest is due, in the Mac's own time zone: late enough for the night to be over, early enough for breakfast.
    static let startHour = 5
    /// Older stories are yesterday's news.
    static let maxStoryAge: TimeInterval = 36 * 60 * 60

    /// When its day began.
    public let start: Date
    /// Most important first.
    public let items: [NewsItem]
    /// Positions in `items` of the stories opened.
    private var opened: Set<Int> = []

    private enum CodingKeys: String, CodingKey {
        case start = "d"
        case items = "n"
        case opened = "r"
    }

    public init(start: Date, items: [NewsItem]) {
        self.start = start
        self.items = items
    }

    /// The IDs of the stories that were opened.
    public var readIDs: Set<String> {
        Set(opened.filter(items.indices.contains).map { items[$0].id })
    }

    /// Marks the stories with one of `ids`, at any outlet, as opened or not. Returns whether that changed anything.
    mutating func mark(_ ids: Set<String>, asRead isRead: Bool) -> Bool {
        let before = opened
        for (index, item) in items.enumerated() where !ids.isDisjoint(with: item.allIDs) {
            if isRead { opened.insert(index) } else { opened.remove(index) }
        }
        return opened != before
    }

    // MARK: Days

    /// When the digest of the day `now` falls in began, and when the next one is due.
    public static func day(of now: Date, calendar: Calendar = .current) -> DateInterval {
        let due = DateComponents(hour: startHour, minute: 0, second: 0)
        let next = calendar.nextDate(after: now, matching: due, matchingPolicy: .nextTime) ?? now.addingTimeInterval(86400)
        let start = calendar.nextDate(after: next, matching: due, matchingPolicy: .nextTime, direction: .backward)
        return DateInterval(start: min(start ?? now, now), end: next)
    }

    /// Whether this is the digest of the day that began at `start`. A few hours off is still the same day: the Mac
    /// may have moved to another time zone.
    func isFor(dayFrom start: Date) -> Bool {
        abs(self.start.timeIntervalSince(start)) < 12 * 60 * 60
    }

    // MARK: Picking

    /// Up to `storyCount` stories: first those that several outlets report (`NewsList.topStoryIDs`), then the first
    /// story of each source in turn, starting with another source every day. One per event and at most two per source.
    /// Roundups, GitHub repositories and old stories are left out.
    public static func pick(from news: NewsList, start: Date, now: Date) -> [NewsItem] {
        let bySource = Dictionary(grouping: news.items, by: \.sourceID)
        let sourceIDs = NewsSource.all.map(\.id).filter { bySource[$0] != nil }
        guard !sourceIDs.isEmpty else { return [] }
        let stories = TopStories.Story.all(in: sourceIDs.map { bySource[$0] ?? [] }, minSources: 1).filter { story in
            !story.isDigest && story.item.source?.kind != .githubTrending
                && now.timeIntervalSince(story.item.date ?? now) <= maxStoryAge
        }
        var picked: [TopStories.Story] = []
        func add(_ story: TopStories.Story) {
            guard picked.count < storyCount,
                  picked.filter({ $0.item.sourceID == story.item.sourceID }).count < TopStories.maxPerSource,
                  !picked.contains(where: { $0.item.id == story.item.id
                      || $0.sharedWords(with: story) >= TopStories.sharedWordsForSameTopic }) else { return }
            picked.append(story)
        }
        for id in news.topStoryIDs {
            stories.first { $0.item.id == id }.map(add)
        }
        let day = Int(start.timeIntervalSince1970 / 86400)
        let turns = sourceIDs.indices.map { sourceIDs[($0 + day) % sourceIDs.count] }
        for round in 1...TopStories.maxPerSource {
            for sourceID in turns where picked.filter({ $0.item.sourceID == sourceID }).count < round {
                for story in stories where story.item.sourceID == sourceID {
                    let count = picked.count
                    add(story)
                    if picked.count > count { break }
                }
            }
        }
        return picked.map(\.item)
    }
}

/// Keeps the digest in one small JSON file next to the cached headlines. The widget picks it, and the widgets and
/// the app mark its stories.
public struct DigestStore: Sendable {
    /// So `NewsCache.usage()` can count the file.
    static let fileName = "digest.json"
    /// Several widgets may ask for a new digest at the same moment.
    private static let lock = NSLock()

    private let fileURL: URL

    public init(directory: URL? = nil) {
        fileURL = (directory ?? NewsCache.defaultDirectory).appendingPathComponent(Self.fileName)
    }

    /// The digest of the day `now` falls in; nil when it hasn't been picked yet.
    public func current(now: Date = Date()) -> DailyDigest? {
        load().flatMap { $0.isFor(dayFrom: DailyDigest.day(of: now).start) ? $0 : nil }
    }

    /// The digest of the day `now` falls in, picked from `news` unless there is one already. Nil when `news` has
    /// nothing suitable.
    public func current(pickingFrom news: NewsList, now: Date = Date()) -> DailyDigest? {
        Self.lock.withLock {
            if let digest = current(now: now) { return digest }
            let start = DailyDigest.day(of: now).start
            let items = DailyDigest.pick(from: news, start: start, now: now)
            guard !items.isEmpty else { return nil }
            let digest = DailyDigest(start: start, items: items)
            save(digest)
            return digest
        }
    }

    /// Marks the digest's stories among `ids` as opened, or as not. Returns whether that changed anything.
    @discardableResult
    public func mark(_ ids: some Sequence<String>, asRead isRead: Bool) -> Bool {
        Self.lock.withLock {
            guard var digest = load(), digest.mark(Set(ids), asRead: isRead) else { return false }
            save(digest)
            return true
        }
    }

    /// Deletes a digest left behind by a widget that is gone.
    public func removeExpired(now: Date = Date()) {
        if let digest = load(), now.timeIntervalSince(digest.start) >= CacheLimits.maxAge {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func load() -> DailyDigest? {
        (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode(DailyDigest.self, from: $0) }
    }

    private func save(_ digest: DailyDigest) {
        guard let data = try? JSONEncoder().encode(digest) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
