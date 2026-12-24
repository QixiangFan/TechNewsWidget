# TechNews Widget

[English](#english) | [中文](#中文)

## English

A native macOS desktop widget (WidgetKit) and companion app for the latest tech news from Chinese and English tech media, Hacker News and GitHub Trending. Each story comes with the outlet's own summary and picture, and stories in the other language are translated on your Mac. No AI summaries, no account, and a small on-disk cache.

![TechNews widgets on the desktop in all four sizes](docs/images/widgets-en.jpg)

**[Download TechNews for Mac](https://github.com/QixiangFan/TechNewsWidget/releases/latest)**: free, for macOS 14 or later on Apple silicon and Intel Macs.

### Install

1. Download `TechNews.dmg` from the [latest release](https://github.com/QixiangFan/TechNewsWidget/releases/latest), open it and drag TechNews into Applications.
2. Open TechNews from Applications. TechNews isn't notarized by Apple (that needs a paid developer account), so the first time macOS says it can't verify the app. Click **Done**, open **System Settings › Privacy & Security**, scroll down to the message about TechNews, click **Open Anyway** and confirm with your password. You only do this once per download.
3. Add the widget: right-click the desktop, choose **Edit Widgets…**, search for TechNews and drag a size onto the desktop or into Notification Center. Right-click a widget and choose **Edit "Tech Headlines"** to pick its category and style. TechNews shows these steps the first time it opens, and again from **Help › How to Add the Widget**.

Or install it from Terminal, which skips the security prompt and also updates an older copy:

```sh
curl -fsSL https://raw.githubusercontent.com/QixiangFan/TechNewsWidget/main/install.sh | bash
```

The script downloads the latest disk image, checks that the app is signed by the TechNews developer (team `75QZKUC6RZ`), copies it into Applications and opens it. macOS doesn't stop the first launch because files downloaded with curl aren't marked as downloaded from the internet. Read [`install.sh`](install.sh) before you run it.

Translation needs macOS 26.4 or later. On older systems, stories show in their original language.

### Update

Once a day TechNews asks GitHub whether a new version is out, and shows "Version x.y is available" in the window's status bar and in **Settings › General › About**. Download the new disk image and drag TechNews into Applications again (replace the old copy), or run the Terminal command above: **Copy Update Command** in Settings puts it on the clipboard. Settings, muted words and the widgets on the desktop stay as they are.

### Uninstall

Remove the widgets (right-click › **Remove Widget**), quit TechNews and drag it from Applications to the Trash. To delete its settings, Read Later and the cache too (about 10 MB at most, plus the snapshots macOS keeps of the widgets):

```sh
rm -rf ~/Library/Group\ Containers/75QZKUC6RZ.com.qixiangfan.TechNews \
    ~/Library/Containers/com.qixiangfan.TechNews ~/Library/Containers/com.qixiangfan.TechNews.NewsWidget
```

### Privacy

TechNews has no account, no ads and no analytics. It connects to the news sources listed below, to the image hosts of their stories, and once a day to GitHub to look for a new version (which you can turn off). Translation runs on your Mac with Apple's Translation framework. The headlines, pictures and translations it keeps, and which stories you opened, stay on your Mac, take about 10 MB at most and are deleted after 3 days. Stories you save to Read Later stay on your Mac too, until you remove them. The app and the widget run in the macOS App Sandbox: they can use the network and their own files, and nothing else on your Mac.

### Two looks

The window and the widgets come in two looks. Pick one under **Settings › General**, and both change at once.

- **Color** (default): the lead story's photo fades into a deep field of its own color, so every day looks different, and titles sit on that field instead of on the photo.
- **Mosaic**: pictures run to every edge with thin gaps between them, titles sit on panels next to the pictures, and the window gets a sidebar with all your categories and topics.

### Widget

The widget comes in all four desktop sizes. Edit a widget to choose its category and its style:

- **Headlines & Images** (default): pictures, summaries and a lead story. The small size shows one story, the medium size two, the large size a lead story and three more (two in the Mosaic look), and the extra-large size a lead story and four more. Summaries appear wherever there is room for them.
- **Headlines Only**: as many titles as fit (3, 6, 8 or 16 per page).

The ‹ and › buttons in the header turn to the previous and next page, wrapping around at either end, and clicking a story opens it in your browser. Stories you've opened turn gray, in the widgets and in the window, so the new ones stand out. Stories without a picture are set as text, the Hacker News category shows each story's rank, and GitHub stories show the owner's avatar. When macOS draws widgets in its monochrome or tinted style (for example while another app is in front), photos stand apart from the titles so everything stays legible.

**Daily Digest** is a second widget, for when you'd rather be done than keep scrolling. Every morning after 5 it picks the five most important stories, and they stay the same all day. Each one you open counts, here, in another widget or in the window, and after the fifth it says "All done for today". The small size goes through the stories one at a time; the medium size lists the titles and the large size adds pictures. Stories that several outlets report come first, then one from each source in turn, starting with another source every day. Morning roundups, GitHub repositories and stories older than 36 hours are left out. No AI is involved.

### App

![The TechNews window](docs/images/window-en.jpg)

The app shows the same news in either look: a lead story and every other story below it. The Daily Digest is here too, with the same five stories and the same count as its widget. ⌘0 opens the digest, ⌘L Read Later, ⌘1–⌘9 switch categories and your topics, and ⌘R refreshes the window and makes the widgets download fresh headlines too. Right-click a story to mark it read or unread, or to copy or share its link. A translated card shows the original title under the translation. On a Hacker News story, click the number of comments to open the discussion instead of the article; when another outlet's report stands in for it, the right-click menu has the discussion too. Closing the window quits the app; the widgets keep updating on their own.

**Read Later** keeps stories past the 3 days after which everything else is deleted. Right-click a story and choose **Save for Later**; a bookmark marks it wherever it shows up, and it stays on the Read Later page until you remove it. Muted words don't hide saved stories, and clearing the cache leaves them alone. TechNews saves the title, link, summary and the address of the picture, not the article itself, for up to 500 stories.

### Settings

Open Settings with ⌘, or the gear button in the window.

- **General**: the look, Color or Mosaic; open TechNews at login; light, dark or system appearance; how often news is refreshed (every 30 minutes to 8 hours, 2 hours by default), which applies to the widgets and the open window; when the widgets last updated, with an **Update Now** button.
  - **About**: the version, the daily check for a new version (on by default) with a **Check Now** button, and a link to this page.
- **Content**
  - **Translation** (on by default): when TechNews runs in Chinese, English stories show their titles and summaries in Chinese, in the widgets and in the window, where each card also shows the original title. When it runs in English, Chinese stories show in English. Translation runs on your Mac with Apple's Translation framework, using the Apple Intelligence models where they are available (macOS 26.4 or later), and nothing is sent anywhere. If the languages aren't on your Mac yet, a **Download…** button asks macOS for them. A few rules keep tech news readable: product names such as "Gemini 4 Argon" stay as they are instead of being translated word by word, so do companies whose names are ordinary words, such as Friend, Muse or Cognition (from a list in [`TranslationText.swift`](NewsKit/Sources/NewsKit/TranslationText.swift)), Hacker News labels such as "Show HN" stay in English, and AI stays "AI". Machine translation still gets names and nuance wrong now and then, which is why the window keeps the original title. Muted words match the original and the translation. Turning translation off deletes the stored translations.
  - **Order**: **Top Stories First** (default) puts the stories that several outlets report on the first page, in the widgets and the window; **By Source** takes one story from each source in turn. No AI is involved: two headlines count as the same story when they share uncommon words such as "World Labs" or "GPT-6.1", which also works between Chinese and English titles. Being near the top of its own feed and being recent count too. Morning roundups can back up other stories but are never moved up themselves. Hacker News and GitHub keep their own ranking.
  - **Reading**: **Dim stories you've read** (on by default) grays out the stories opened in the widgets or the window. Which stories you opened is kept on your Mac only, without their addresses, and deleted after 3 days; turning the setting off deletes it at once. The Daily Digest widget keeps counting its own five stories either way.
  - **Widget Sources**: turn individual sources on or off for the widgets, for example to leave Hacker News and GitHub out of the "All" mix. The app window always shows every source. A widget whose category has every source turned off says so. Under each source it says when it was last updated, or since when it hasn't answered.
  - **Muted Words**: hide stories whose title or summary mentions a word, in the widgets and in the window. English words match whole words (and their plural), so "AI" hides "AI chips" and "苹果发布AI新功能" but not "said" or "OpenAI"; Chinese words match anywhere.
- **Topics**: up to five of your own, each with a name and the words that belong to it, such as "Nintendo" with "Switch" and "任天堂". Suggestions such as Apple, Electric Cars or Chips come with words in both languages. A topic collects the stories from every source whose title mentions one of its words, matched like muted words. It becomes a tab in the window, and a widget shows it once you edit the widget and choose **Custom Topic** as its category.
- **Storage**: how much space the widget cache takes (headlines, translations, pictures and the stories you read), and a button to clear it. Read Later isn't part of it.

The app and the widget share these settings and the widget's cache through an App Group, `<Team ID>.com.qixiangfan.TechNews` (see the `.entitlements` files). The code reads the group from its own entitlements, so building with a different team needs no code changes.

### Sources

| Category | Sources |
|---|---|
| AI | Stories about AI from every source below |
| Chinese media | IT之家, 少数派, 爱范儿, 雷峰网 (RSS), 量子位 (WordPress API with RSS fallback) |
| English media | The Verge, Ars Technica (RSS / Atom); TechCrunch ([WordPress REST API](https://developer.wordpress.org/rest-api/), which includes featured images, with its RSS feed as a fallback) |
| Hacker News | Front page via the [Algolia HN API](https://hn.algolia.com/api) |
| GitHub | [Trending](https://github.com/trending) (daily), with the GitHub search API as a fallback |

Summaries and pictures come from the sources themselves: the feed's description or the article's first paragraphs (with datelines, bylines, "read more" links and newsletter plugs removed), and the article's lead image. 少数派 and Hacker News provide no pictures, and Hacker News link posts have no summary.

The AI category goes by the words in a title, such as "AI", "language model", "Claude" or "大模型"; for GitHub and 量子位 the summary counts too. No AI is involved. The words are listed in [`AITopic.swift`](NewsKit/Sources/NewsKit/AITopic.swift). Your own topics (see [Settings](#settings)) work the same way.

Sources are listed in [`NewsKit/Sources/NewsKit/NewsSource.swift`](NewsKit/Sources/NewsKit/NewsSource.swift). To add or remove one, edit that list.

### Design

- All sources are fetched concurrently with an 8 s timeout. If one source fails, its earlier headlines stay and the others are updated. It is asked again after 15 minutes, then after 30, 60 and so on up to the refresh interval, without downloading the others again.
- **Reported twice, shown once.** When outlets run the same story, one card or row stands for all of them and says "also in The Verge". The one with a picture stays, and right-clicking its card in the window opens the others. Headlines have to share at least three uncommon words that make up half of the shorter one, within 48 hours, so some repeats still get through; hiding a different story would be worse.
- **Downloaded once.** All widgets and the window share one copy of each source, so an "All" and an "AI" widget next to each other download every feed once, not twice. Categories are put together from that copy when they are shown.
- A category's headlines are interleaved round-robin, so every source appears near the top.
- **Small cache.** Each source is one JSON file, overwritten on every refresh. It holds at most 30 items, with titles truncated to 120 characters and summaries to 100, and is hard-capped at 32 KB. In practice all ten files together take about 80 KB.
- **Small thumbnails.** The widget only downloads pictures for the page on screen and asks the image host for a resized copy, so a 4 MB original arrives as about 17 KB. Thumbnails are stored as JPEGs of at most 320 px, typically 5–20 KB each; the lead story gets a sharper copy in all sizes but the small one, 640 px (about 40 KB) or, in the extra-large size, 960 px (about 70 KB). The folder is capped at 10 MB, enough to turn back through several categories without downloading a picture twice; it drops the oldest first, and anything after 3 days. Altogether the widgets' cache stays under about 10 MB.
- **Translations are made once.** They are kept in one small JSON file per language, keyed by a hash of the original text (so the file holds no copy of the news) and capped at 64 KB; typically it takes 5–30 KB. Translations no list has shown for 3 days are dropped. A widget refresh spends at most 6 seconds translating, the stories on screen first, and another refresh a minute later picks up the rest. The window translates the stories it shows and shares the translations with the widgets.
- Networking uses an ephemeral `URLSession` with no `URLCache`, so feeds and images are never written to disk, apart from the thumbnails above. The app keeps pictures in memory only.
- Cache files and thumbnails older than 3 days (or unreadable) are deleted on every widget refresh, including those of sources that are turned off.
- The cache lives in the App Group's container, so the app's settings can show its size and clear it.

All limits live in [`NewsKit/Sources/NewsKit/NewsCache.swift`](NewsKit/Sources/NewsKit/NewsCache.swift).

### Build from source

1. Install Xcode 26 or later. The app itself runs on macOS 14 or later.
2. Open `TechNews/TechNews.xcodeproj`. For both the TechNews and the NewsWidget target, choose your team under **Signing & Capabilities**. The App Group follows your Team ID by itself.
3. Run the TechNews scheme.

`scripts/package.sh` builds a release and wraps it in `build/TechNews.dmg`. It first checks that the app and the widget are signed by one team, are sandboxed, can't be attached to by a debugger and still launch on macOS 14.

#### Try the data layer

Requires Swift 5.10+ (Xcode or the Command Line Tools) on macOS 14+.

```sh
cd NewsKit
swift run newsdump                     # summary of every source, merged stories and cache sizes
swift run newsdump hn                  # every item from one source, with summaries and image URLs
                                       # (ithome, sspai, ifanr, leiphone, qbitai, verge, techcrunch, ars, hn, github)
swift run newsdump verge --thumbnails  # also download that source's thumbnails and print their sizes
swift run newsdump hn --translate      # also translate that source on this Mac (macOS 26.4+) and print the translations
swift test                             # offline parser, cache, thumbnail and translation-rule tests
```

### Releasing a new version

1. In Xcode, raise **Version** (`MARKETING_VERSION`) of both targets, TechNews and NewsWidget, for example to 1.2.
2. Run `scripts/package.sh`.
3. Commit and push.
4. On GitHub, open **Releases › Draft a new release**, create the tag `v1.2`, attach `build/TechNews.dmg` and publish. Keep the file name `TechNews.dmg`: the download link and `install.sh` look for it.

Installed copies see the new version within a day. Sign every release with the same team: the App Group is named after the team, so a release signed by another team can't see the settings and the widgets' cache of the one before.

### License

[MIT](LICENSE)

---

## 中文

一个 macOS 原生桌面小组件（WidgetKit）和配套 App，显示最新的科技资讯。来源包括中文科技媒体、英文科技媒体、Hacker News 和 GitHub Trending。每条资讯都带媒体自己写的摘要和配图，另一种语言的资讯会在本机翻译后显示。不做 AI 摘要，不需要账号，本地缓存很小。

![桌面上四种尺寸的 TechNews 小组件](docs/images/widgets-zh.jpg)

**[下载 TechNews for Mac](https://github.com/QixiangFan/TechNewsWidget/releases/latest)**：免费，支持 macOS 14 或更高版本，苹果芯片和 Intel 芯片的 Mac 都能用。

### 安装

1. 从[最新版本](https://github.com/QixiangFan/TechNewsWidget/releases/latest)下载 `TechNews.dmg`，打开后把 TechNews 拖到「应用程序」。
2. 从「应用程序」打开 TechNews。TechNews 没有经过苹果公证（公证需要付费开发者账号），所以第一次打开时 macOS 会提示无法验证这个 App。点「完成」，然后打开「系统设置 › 隐私与安全性」，往下找到关于 TechNews 的提示，点「仍要打开」，再输入密码确认。每次下载只需要这样做一次。
3. 添加小组件：右键点按桌面，选择「编辑小组件…」，搜索 TechNews，把喜欢的尺寸拖到桌面或通知中心。右键点按小组件，选择「编辑“科技资讯”」，可以挑选分类和样式。TechNews 第一次打开时会显示这几步，之后也可以从「帮助 › 如何添加小组件」再打开。

也可以在“终端”里安装。这样不会弹出安全提示，再运行一次就是更新：

```sh
curl -fsSL https://raw.githubusercontent.com/QixiangFan/TechNewsWidget/main/install.sh | bash
```

这个脚本会下载最新的磁盘映像，确认 App 是由 TechNews 的开发者签名的（团队 `75QZKUC6RZ`），然后拷进「应用程序」并打开。用 curl 下载的文件不会被标记成“从网上下载”，所以 macOS 不会拦下第一次打开。运行之前可以先看看 [`install.sh`](install.sh) 的内容。

翻译需要 macOS 26.4 或更高版本。系统更旧时，资讯以原文显示。

### 更新

TechNews 每天向 GitHub 查询一次有没有新版本，有的话会在窗口底部的状态栏和「设置 › 通用 › 关于」里显示“新版本 x.y 可用”。下载新的磁盘映像，再把 TechNews 拖进「应用程序」替换旧版就行；也可以运行上面那条终端命令，设置里的「拷贝更新命令」会把它放进剪贴板。设置、屏蔽词和桌面上的小组件都会保留。

### 卸载

先删掉小组件（右键点按 › 「移除小组件」），退出 TechNews，再把它从「应用程序」拖进废纸篓。如果想把设置、稍后读和缓存也删掉（最多约 10 MB，另加 macOS 自己保存的小组件快照）：

```sh
rm -rf ~/Library/Group\ Containers/75QZKUC6RZ.com.qixiangfan.TechNews \
    ~/Library/Containers/com.qixiangfan.TechNews ~/Library/Containers/com.qixiangfan.TechNews.NewsWidget
```

### 隐私

TechNews 没有账号、没有广告，也不做任何统计。它只连接下面列出的新闻来源和这些资讯的图片地址，另外每天连接一次 GitHub 检查新版本（可以关闭）。翻译由苹果的 Translation 框架在本机完成。它保存的新闻、图片、译文和已读记录只留在你的 Mac 上，最多约 10 MB，3 天后自动删除。存到“稍后读”的新闻也只留在你的 Mac 上，直到你移除。App 和小组件都运行在 macOS 的 App 沙盒里，只能联网和读写自己的文件，碰不到 Mac 上的其他东西。

### 两种风格

窗口和小组件有两种风格，在「设置 › 通用」里选，选完两边一起变。

- **取色**（默认）：头条的照片渐渐融进从它自己身上取的深色里，所以每天的颜色都不一样；标题放在这片颜色上，不压照片。
- **满版**：照片铺满到边，中间只留细缝；标题放在照片旁边的色块上；窗口左侧有边栏，列出所有分类和话题。

### 小组件

支持桌面上的全部四种尺寸。编辑小组件时可以选择分类和样式：

- **图文**（默认）：图片、摘要和头条。小号显示一条资讯；中号显示两条；大号显示一条头条和另外三条（满版是两条）；超大显示一条头条和另外四条。空间允许时，资讯下方会显示摘要。
- **仅标题**：放下尽可能多的标题（每页 3、6、8 或 16 条）。

点标题栏里的 ‹ 和 › 前后翻页，翻到头会接着从另一端开始；点资讯会在浏览器中打开。打开过的资讯会变灰，小组件和窗口都一样，新的资讯就更显眼。没有配图的资讯只排文字，Hacker News 分类显示每条的排名，GitHub 的资讯显示作者头像。macOS 用单色或着色样式显示小组件时（例如正在使用别的 App），照片会和标题分开，保证看得清。

**今日要点**是另一个小组件，适合想看完就收工的人。每天早上 5 点后，它会选出最重要的五条新闻，之后一整天不变。不管是在这里、在别的小组件还是在窗口里打开，都算读过；五条都打开后，会显示“今天看完了”。小号一次显示一条，看完一条换下一条；中号列出标题；大号还带图片。多家媒体都在报道的新闻排在前面，剩下的名额由各个来源轮流填补，每天从不同的来源开始。早报合集、GitHub 项目和超过 36 小时的新闻不会入选。这里不用 AI。

### 主 App

![TechNews 窗口](docs/images/window-zh.jpg)

App 用同样的风格显示这些资讯：一条头条，下面是其他资讯。“今日要点”也在这里，五条新闻和已读进度都与小组件一致。⌘0 打开今日要点，⌘L 打开稍后读，⌘1–⌘9 切换分类和自定义话题，⌘R 刷新窗口，同时让小组件重新下载资讯。右键点按资讯可以标记为已读或未读，也可以拷贝或分享链接。翻译过的资讯会在译文下方显示原标题。Hacker News 的资讯可以点评论数，直接打开讨论页；如果这条新闻显示的是另一家媒体的报道，右键菜单里也能打开讨论页。关闭窗口即退出 App，小组件会自己继续更新。

**稍后读**用来留住想看的新闻，其他内容 3 天后都会删除，它不会。右键点按一条资讯，选择“存到稍后读”，之后它无论出现在哪里都带一个小书签，并一直留在“稍后读”页面，直到你移除。屏蔽词不会隐藏已收藏的新闻，清除缓存也不影响它们。TechNews 保存的是标题、链接、摘要和图片地址，不保存文章正文，最多 500 条。

### 设置

按 ⌘, 或点窗口里的齿轮按钮打开设置。

- **通用**：风格（取色或满版）；登录时打开 TechNews；外观（跟随系统、浅色、深色）；刷新间隔（30 分钟到 8 小时，默认 2 小时），同时适用于小组件和打开着的窗口；小组件上次更新的时间，以及“立即更新”按钮。
  - **关于**：版本号；每天检查一次新版本（默认开启），以及“立即检查”按钮；本页面的链接。
- **内容**
  - **翻译**（默认开启）：TechNews 以中文运行时，英文资讯的标题和摘要会显示成中文，小组件和窗口都生效，窗口里的卡片还会在下方显示原标题；以英文运行时，中文资讯会显示成英文。翻译由苹果的 Translation 框架在本机完成，有 Apple Intelligence 时使用它的模型（需要 macOS 26.4 或更高版本），不会把内容发送到任何地方。如果本机还没有对应的语言，可以点“下载…”让 macOS 下载。另外有几条规则让科技新闻更好读：“Gemini 4 Argon”这类产品名保持原样，不会被逐词翻译；Friend、Muse、Cognition 这类本身是普通单词的公司名也保留英文（名单在 [`TranslationText.swift`](NewsKit/Sources/NewsKit/TranslationText.swift) 里）；“Show HN”这类 Hacker News 标签保留英文；AI 不会被译成“人工智能”。机器翻译仍会偶尔译错名称或语气，所以窗口里保留了原标题。屏蔽词同时匹配原文和译文。关闭翻译会删除已保存的译文。
  - **排序**：选“重要新闻优先”（默认）时，多家媒体都在报道的新闻会排到第一页，小组件和窗口都生效；选“按来源轮流”时，每个来源轮流取一条。这里不用 AI：两个标题共有“World Labs”“GPT-6.1”这类少见的词，就算作同一条新闻，中英文标题之间也能匹配上。在自己来源里排得越靠前、越新，也越靠前。“早报”一类的合集可以为别的新闻作证，但自己不会被提到前面。Hacker News 和 GitHub 保持它们自己的排名。
  - **阅读**：“变灰显示读过的新闻”（默认开启）会把在小组件或窗口里打开过的资讯显示成灰色。打开过哪些资讯只记在你的 Mac 上，不保存网址，3 天后自动删除；关闭这个设置会立刻删除。“今日要点”小组件不受影响，仍会记住当天五条里读过哪几条。
  - **小组件新闻来源**：单独打开或关闭小组件里的每个来源，比如让“全部”分类里不出现 Hacker News 和 GitHub。App 窗口始终显示全部来源。如果某个小组件所选分类的来源全被关闭，小组件上会给出提示。每个来源下方会显示上次更新的时间；没有回应时，显示从什么时候开始的。
  - **屏蔽词**：标题或摘要里含有屏蔽词的资讯，在小组件和窗口里都不显示。英文按整个单词匹配（包括复数），所以屏蔽“AI”会隐藏“AI chips”和“苹果发布AI新功能”，但不会隐藏“said”或“OpenAI”；中文词在任何位置出现都算。
- **话题**：最多五个，每个话题有自己的名称和一组词，比如“任天堂”配上“Switch”“Nintendo”。也可以从苹果、电动车、芯片等建议开始，这些建议自带中英文两种语言的词。话题会从所有来源里收集标题提到这些词的新闻，匹配方式和屏蔽词一样。每个话题在窗口里都有自己的标签页；要在小组件里显示，编辑小组件，把分类设为“自定义话题”即可。
- **存储空间**：小组件缓存占用的空间（新闻列表、译文、图片和已读记录），以及清除缓存的按钮。稍后读不算在内。

App 和小组件通过 App Group（`<Team ID>.com.qixiangfan.TechNews`，见 `.entitlements` 文件）共享这些设置和小组件的缓存。代码从自身的 entitlements 里读取 App Group 名称，所以换成别的开发者团队编译时不用改代码。

### 资讯来源

| 分类 | 来源 |
|---|---|
| AI | 从下面所有来源里挑出的 AI 新闻 |
| 中文媒体 | IT之家、少数派、爱范儿、雷峰网（RSS）、量子位（WordPress API，失败时改用 RSS） |
| 英文媒体 | The Verge、Ars Technica（RSS / Atom）；TechCrunch（[WordPress REST API](https://developer.wordpress.org/rest-api/)，带封面图，拿不到时改用 RSS） |
| Hacker News | 首页，通过 [Algolia HN API](https://hn.algolia.com/api) 获取 |
| GitHub | [Trending](https://github.com/trending) 日榜，拿不到时改用 GitHub 搜索 API |

摘要和图片都来自各个来源自己：订阅里的简介或正文开头几段（去掉电头、署名、“查看全文”链接和公众号推广），以及文章的首图。少数派和 Hacker News 没有配图，Hacker News 的链接帖没有摘要。

AI 分类按标题里的词来挑，比如“AI”“大模型”“智能体”“Claude”；GitHub 和量子位还会看摘要。这里不用 AI。这些词列在 [`AITopic.swift`](NewsKit/Sources/NewsKit/AITopic.swift) 里。自定义话题（见[设置](#设置)）用的是同样的方法。

来源清单在 [`NewsKit/Sources/NewsKit/NewsSource.swift`](NewsKit/Sources/NewsKit/NewsSource.swift)，增删来源改这个列表就行。

### 设计

- 所有来源并发请求，每个超时 8 秒；某个来源失败时，保留它上次的新闻，其他来源照常更新。失败的来源会在 15 分钟后重试，之后间隔 30、60 分钟逐渐拉长，最长不超过刷新间隔；重试时不会重新下载其他来源。
- **重复的新闻只显示一次。** 几家媒体报道同一件事时，只留一条，并注明“另见 The Verge”。优先留下有配图的那条；在窗口里右键点按卡片，可以打开其他媒体的报道。两个标题要有至少三个相同的少见词、占较短标题的一半以上，并且发布时间相差不超过 48 小时，才算同一件事。所以偶尔还会看到重复的，但这好过把另一条新闻误藏起来。
- **只下载一次。** 所有小组件和窗口共用每个来源的同一份新闻，所以同时放“全部”和“AI”两个小组件时，每个来源只下载一次。各个分类在显示时从这份新闻里组合出来。
- 同一分类里的多个来源轮流穿插排序，保证每个来源都能出现在靠前的位置。
- **缓存很小。** 每个来源只存一个 JSON 文件，每次刷新整体覆盖；最多 30 条，标题截断到 120 字，摘要截断到 100 字，单个文件不超过 32 KB。实际十个文件合计约 80 KB。
- **缩略图很小。** 小组件只下载当前页的图片，并请图床先把图缩小，一张 4 MB 的原图下载下来只有约 17 KB。缩略图存成最长边不超过 320 像素的 JPEG，一般每张 5–20 KB；除小号外，头条用更清晰的版本：640 像素（约 40 KB），超大号用 960 像素（约 70 KB）。整个目录不超过 10 MB，够存下好几个分类的所有页，往回翻不用重新下载；超出时先删最旧的，超过 3 天的也会删除。小组件的全部缓存合计不超过约 10 MB。
- **译文只翻译一次。** 每种语言的译文存成一个小 JSON 文件，以原文的哈希值作为键（文件里不存新闻原文），上限 64 KB，一般占 5–30 KB；3 天没有显示过的译文会被删除。小组件每次刷新最多花 6 秒翻译，先翻当前页，剩下的由一分钟后的下一次刷新接着翻。窗口会翻译它显示的资讯，并和小组件共用译文。
- 网络请求使用 ephemeral `URLSession`，并关闭了 `URLCache`，除了上面的缩略图，订阅原文和图片都不会写入磁盘。App 里的图片只放在内存中。
- 每次小组件刷新时，都会删除超过 3 天或已损坏的缓存文件和缩略图，包括已经关闭的来源。
- 缓存放在 App Group 的共享目录里，所以 App 的设置能显示缓存大小并清除缓存。

所有上限都定义在 [`NewsKit/Sources/NewsKit/NewsCache.swift`](NewsKit/Sources/NewsKit/NewsCache.swift)。

### 从源码编译

1. 安装 Xcode 26 或更高版本。App 本身支持 macOS 14 或更高版本。
2. 打开 `TechNews/TechNews.xcodeproj`，在 TechNews 和 NewsWidget 两个 target 的「Signing & Capabilities」里选择你自己的团队。App Group 会自动跟着你的 Team ID 变。
3. 运行 TechNews scheme。

`scripts/package.sh` 会编译发布版，并打包成 `build/TechNews.dmg`。打包前它会先检查：App 和小组件由同一个团队签名、都开启了沙盒、不允许调试器附加，并且在 macOS 14 上也能启动。

#### 试用数据层

需要 macOS 14 或更高版本，以及 Swift 5.10 或更高版本（装了 Xcode 或 Command Line Tools 即可）。

```sh
cd NewsKit
swift run newsdump                     # 所有来源概况、合并的新闻和缓存大小
swift run newsdump hn                  # 某个来源的全部条目，含摘要和图片地址
                                       # （可选：ithome, sspai, ifanr, leiphone, qbitai, verge, techcrunch, ars, hn, github）
swift run newsdump verge --thumbnails  # 同时下载这个来源的缩略图，并打印大小
swift run newsdump hn --translate      # 同时在本机翻译这个来源（需要 macOS 26.4+），并打印译文
swift test                             # 离线的解析、缓存、缩略图和翻译规则测试
```

### 发布新版本

1. 在 Xcode 里把 TechNews 和 NewsWidget 两个 target 的「Version」（`MARKETING_VERSION`）都调高，比如改成 1.2。
2. 运行 `scripts/package.sh`。
3. commit 并推送。
4. 在 GitHub 上打开「Releases › Draft a new release」，新建 tag `v1.2`，附上 `build/TechNews.dmg`，然后发布。文件名要保持 `TechNews.dmg`，下载链接和 `install.sh` 都按这个名字找。

已经安装的 TechNews 会在一天之内看到新版本。每个版本都要用同一个团队签名：App Group 是按团队命名的，换了团队签名的新版本读不到旧版本的设置和小组件缓存。

### 许可证

[MIT](LICENSE)
