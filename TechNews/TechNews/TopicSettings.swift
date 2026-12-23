import NewsKit
import SwiftUI

/// The Topics tab of the Settings window: the user's topics, each with a name and its words, and suggestions to
/// start from. Topics become tabs in the window and choices for the widgets.
struct TopicSettings: View {
    @AppStorage(NewsSettings.Key.topics, store: AppGroup.defaults) private var storedTopics = ""
    @State private var draft = ""

    var body: some View {
        let topics = NewsTopic.decode(storedTopics)
        let suggestions = Self.suggestions.filter { suggestion in !topics.contains { $0.name == suggestion.name } }
        Form {
            ForEach(topics) { topic in
                TopicSection(topic: binding(to: topic)) { remove(topic) }
            }
            Section {
                if topics.count < NewsTopic.maxCount {
                    HStack {
                        TextField("Topic name", text: $draft, prompt: Text("Name a topic, e.g. Nintendo"))
                            .labelsHidden()
                            .onSubmit(addDraft)
                        Button("Add", action: addDraft)
                            .disabled(trimmedDraft.isEmpty)
                    }
                    if !suggestions.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(suggestions) { suggestion in
                                Button {
                                    add(name: suggestion.name, words: suggestion.words, symbol: suggestion.symbol)
                                } label: {
                                    Label(suggestion.name, systemImage: suggestion.symbol ?? "number")
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                } else {
                    Text("You have \(NewsTopic.maxCount) topics, the most there can be. Delete one to add another.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("New Topic")
            } footer: {
                Text("A topic collects the stories from every source whose title mentions one of its words. Add words in both English and Chinese, since the sources write in both. Each topic becomes a tab in the TechNews window. To show one in a widget, edit the widget and choose Custom Topic as its category.")
                    .settingsFooter()
            }
        }
        .formStyle(.grouped)
        .onChange(of: storedTopics) { WidgetReloader.reloadSoon() }
    }

    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The name is the first word, so a new topic finds stories right away.
    private func addDraft() {
        guard !trimmedDraft.isEmpty else { return }
        add(name: trimmedDraft, words: [trimmedDraft])
        draft = ""
    }

    private func add(name: String, words: [String], symbol: String? = nil) {
        var topics = NewsTopic.decode(storedTopics)
        guard topics.count < NewsTopic.maxCount else { return }
        topics.append(NewsTopic(name: name, words: words, color: NewsTopic.freeColor(besides: topics, of: NewsTopic.palette.count),
                                symbol: symbol))
        withAnimation(.snappy) {
            storedTopics = NewsTopic.encode(topics)
        }
    }

    private func remove(_ topic: NewsTopic) {
        withAnimation(.snappy) {
            storedTopics = NewsTopic.encode(NewsTopic.decode(storedTopics).filter { $0.id != topic.id })
        }
    }

    private func binding(to topic: NewsTopic) -> Binding<NewsTopic> {
        Binding {
            NewsTopic.decode(storedTopics).first { $0.id == topic.id } ?? topic
        } set: { changed in
            storedTopics = NewsTopic.encode(NewsTopic.decode(storedTopics).map { $0.id == changed.id ? changed : $0 })
        }
    }

    /// Words that have few other meanings, in both languages of the sources.
    static let suggestions: [NewsTopic] = [
        NewsTopic(id: "apple", name: String(localized: "Apple"),
                  words: ["Apple", "iPhone", "iPad", "Mac", "MacBook", "iOS", "macOS", "AirPods", "Vision Pro", "苹果"],
                  symbol: "laptopcomputer"),
        NewsTopic(id: "cars", name: String(localized: "Electric Cars"),
                  words: ["EV", "electric car", "electric vehicle", "electric truck", "Tesla", "Rivian", "BYD", "robotaxi",
                          "电动车", "电动汽车", "新能源", "特斯拉", "比亚迪", "小米汽车", "蔚来", "小鹏", "理想汽车", "智驾"],
                  symbol: "bolt.car.fill"),
        NewsTopic(id: "robots", name: String(localized: "Robots"),
                  words: ["robot", "robotic", "robotics", "humanoid", "Optimus", "Unitree", "Boston Dynamics",
                          "机器人", "具身智能", "宇树", "机械臂"],
                  symbol: "gearshape.2.fill"),
        NewsTopic(id: "space", name: String(localized: "Space"),
                  words: ["SpaceX", "NASA", "rocket", "satellite", "Starship", "Starlink", "Blue Origin", "astronaut", "spacecraft",
                          "航天", "火箭", "卫星", "飞船", "空间站", "星舰"],
                  symbol: "moon.stars.fill"),
        NewsTopic(id: "chips", name: String(localized: "Chips"),
                  words: ["chip", "chipmaker", "semiconductor", "GPU", "CPU", "Nvidia", "AMD", "Intel", "TSMC", "Qualcomm",
                          "芯片", "半导体", "英伟达", "英特尔", "台积电", "高通", "处理器", "显卡"],
                  symbol: "cpu.fill"),
        NewsTopic(id: "games", name: String(localized: "Games"),
                  words: ["game", "gaming", "gamer", "Nintendo", "PlayStation", "Xbox", "Steam Deck", "游戏", "任天堂", "电竞"],
                  symbol: "gamecontroller.fill"),
        NewsTopic(id: "security", name: String(localized: "Security"),
                  words: ["hackers", "hacked", "malware", "ransomware", "vulnerability", "vulnerabilities", "data breach", "zero-day",
                          "spyware", "黑客", "漏洞", "网络安全", "勒索软件", "数据泄露"],
                  symbol: "lock.shield.fill"),
    ]
}

/// One topic: its name, its words and how many stories it finds now.
private struct TopicSection: View {
    @Binding var topic: NewsTopic
    let remove: () -> Void
    @State private var name: String
    @State private var storyCount: Int?

    init(topic: Binding<NewsTopic>, remove: @escaping () -> Void) {
        _topic = topic
        self.remove = remove
        _name = State(initialValue: topic.wrappedValue.name)
    }

    var body: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: topic.symbolName)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(topic.accentColor)
                    .frame(width: 20)
                TextField("Topic name", text: $name)
                    .labelsHidden()
                    .fontWeight(.semibold)
                    .onChange(of: name) {
                        // An emptied field keeps the last name, so the tab always has one.
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { topic.name = trimmed }
                    }
                if let storyCount {
                    Text("\(storyCount) stories now")
                        .foregroundStyle(.secondary)
                }
                Button(role: .destructive, action: remove) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete this topic")
                .accessibilityLabel(Text("Delete this topic"))
            }
            WordsEditor(words: $topic.words, label: "Word", prompt: "Add words, e.g. Switch, 任天堂")
        }
        .task(id: topic.words) {
            let section = NewsSection.topic(topic)
            storyCount = NewsLibrary.shared.list(from: section.sources, including: section.includes).items.count
        }
    }
}
