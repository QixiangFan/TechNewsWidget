import Foundation
import NewsKit
import Observation

/// Asks GitHub whether a newer release of TechNews is out: at launch at most once a day while Settings allow it,
/// and whenever Settings ask. A newer release shows in the window's status bar with a link to its page.
/// The request is the only one TechNews makes besides the news sources and their pictures.
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    struct Release: Equatable {
        /// "1.1", without the tag's leading "v".
        let version: String
        let page: URL
    }

    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case failed
    }

    /// The outcome of the latest check, for Settings.
    private(set) var status = Status.idle
    /// The newer release the latest successful check found, for the window.
    private(set) var newerRelease: Release?

    static let repository = URL(string: "https://github.com/QixiangFan/TechNewsWidget")!
    /// Installs the latest release from Terminal (see install.sh). Unlike a downloaded disk image, macOS doesn't
    /// ask to confirm the first launch of an app installed this way.
    static let updateCommand = "curl -fsSL https://raw.githubusercontent.com/QixiangFan/TechNewsWidget/main/install.sh | bash"
    private static let latestRelease = URL(string: "https://api.github.com/repos/QixiangFan/TechNewsWidget/releases/latest")!
    private static let checkInterval: TimeInterval = 24 * 60 * 60

    /// The running version and build, e.g. "1.0" and "42".
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

    /// Checks at launch, unless automatic checks are off or the last check was less than a day ago.
    /// Debug builds only check when asked.
    func checkIfDue() {
        let defaults = AppGroup.defaults
        let isOn = defaults.object(forKey: NewsSettings.Key.checksForUpdates) as? Bool ?? true
        let lastCheck = defaults.object(forKey: NewsSettings.Key.lastUpdateCheck) as? Date ?? .distantPast
        guard !AppBuild.isDebug, isOn, Date.now.timeIntervalSince(lastCheck) >= Self.checkInterval else { return }
        Task { await check() }
    }

    func check() async {
        guard status != .checking else { return }
        status = .checking
        let result = await Self.latestStatus()
        status = result
        switch result {
        case let .available(release):
            newerRelease = release
        case .upToDate:
            newerRelease = nil
        default:
            break
        }
        if result != .failed {
            AppGroup.defaults.set(Date.now, forKey: NewsSettings.Key.lastUpdateCheck)
        }
    }

    private static func latestStatus() async -> Status {
        var request = URLRequest(url: latestRelease)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.newsKit.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
            case 200..<300:
                let latest = try JSONDecoder().decode(LatestRelease.self, from: data)
                let version = latest.tagName.hasPrefix("v") ? String(latest.tagName.dropFirst()) : latest.tagName
                guard isVersion(version, newerThan: Self.version) else { return .upToDate }
                // The link opens from the window, so it must lead to GitHub.
                let isOnGitHub = latest.htmlURL.scheme == "https" && latest.htmlURL.host == "github.com"
                let page = isOnGitHub ? latest.htmlURL : repository.appending(path: "releases/latest")
                return .available(Release(version: version, page: page))
            case 404:
                // Nothing has been released yet.
                return .upToDate
            default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// Compares dotted version numbers part by part, so "1.10" is newer than "1.9" and "1.0.1" than "1.0".
    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let parts = { (version: String) in version.split(separator: ".").map { Int($0) ?? 0 } }
        let (new, old) = (parts(candidate), parts(current))
        for index in 0..<max(new.count, old.count) {
            let (a, b) = (index < new.count ? new[index] : 0, index < old.count ? old[index] : 0)
            if a != b { return a > b }
        }
        return false
    }

    nonisolated private struct LatestRelease: Decodable {
        let tagName: String
        let htmlURL: URL

        private enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }
}
