import Foundation

struct InstalledVersion: Equatable {
    let number: String
    let build: String?

    init?(info: [String: Any]) {
        guard let number = info["CFBundleShortVersionString"] as? String,
              !number.isEmpty else { return nil }
        self.number = number
        let build = info["CFBundleVersion"] as? String
        self.build = build.flatMap { $0.isEmpty ? nil : $0 }
    }
}

enum SignedUpdateChannel {
    static func isConfigured(info: [String: Any]) -> Bool {
        guard let url = info["SUFeedURL"] as? String,
              let feed = URLComponents(string: url),
              feed.scheme == "https", let host = feed.host, !host.isEmpty,
              feed.user == nil, feed.password == nil,
              let key = info["SUPublicEDKey"] as? String,
              Data(base64Encoded: key)?.count == 32 else { return false }
        return true
    }
}

/// Semantic version used only to decide whether a published release is newer
/// than the installed app.
///
/// Comparison criterion (conservative SemVer):
/// - An optional leading `v`/`V` and surrounding whitespace are ignored, so
///   `0.2.0` and `v0.2.0` are the same version. Build metadata after `+` is
///   ignored for precedence, as in SemVer.
/// - The numeric core has 1 to 3 dot-separated components; missing components
///   count as 0 (`1.0` == `1.0.0`). A component that is not a non-negative
///   integer makes the whole version unparseable.
/// - A prerelease suffix after `-` (e.g. `-rc.1`) sorts *before* the same core
///   without a suffix (`1.0.0-rc.1` < `1.0.0`), per SemVer. Suffix identifiers
///   compare dot by dot: numeric identifiers numerically (`rc.2` < `rc.10`),
///   numeric identifiers before alphanumeric ones, alphanumeric identifiers
///   lexically, and a shorter suffix before a longer one with the same prefix.
/// - Anything unparseable is never treated as "newer": `UpdateChecker`
///   reports `.failed` instead of claiming an update (or that the app is
///   up to date) on the basis of a version it could not read.
struct SemanticVersion: Comparable, Equatable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int
    let prerelease: [String]

    init?(string: String) {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        // Build metadata (`+build.1`) does not affect precedence.
        if let plus = text.firstIndex(of: "+") {
            text = String(text[..<plus])
        }
        var prerelease: [String] = []
        var core = text
        if let dash = text.firstIndex(of: "-") {
            core = String(text[..<dash])
            let suffix = text[text.index(after: dash)...]
            guard !suffix.isEmpty else { return nil }
            prerelease = suffix.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard prerelease.allSatisfy({ !$0.isEmpty }) else { return nil }
        }
        guard !core.isEmpty else { return nil }
        let components = core.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(components.count) else { return nil }
        var numbers: [Int] = []
        for component in components {
            guard let value = Int(component), value >= 0,
                  component.allSatisfy(\.isNumber) else { return nil }
            numbers.append(value)
        }
        while numbers.count < 3 { numbers.append(0) }
        major = numbers[0]
        minor = numbers[1]
        patch = numbers[2]
        self.prerelease = prerelease
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        // A release outranks any prerelease of the same core.
        if lhs.prerelease.isEmpty != rhs.prerelease.isEmpty {
            return !lhs.prerelease.isEmpty
        }
        for (left, right) in zip(lhs.prerelease, rhs.prerelease) {
            if left == right { continue }
            let leftNumber = Int(left)
            let rightNumber = Int(right)
            switch (leftNumber, rightNumber) {
            case let (left?, right?):
                return left < right
            case (_?, nil):
                // SemVer: numeric identifiers sort before alphanumeric ones.
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return left < right
            }
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

/// The two fields of GitHub's "latest release" response that FaroFur uses.
/// Extra fields returned by the API are ignored.
struct GitHubLatestRelease: Equatable, Sendable {
    let tagName: String
    let htmlURL: URL?

    init(tagName: String, htmlURL: URL?) {
        self.tagName = tagName
        self.htmlURL = htmlURL
    }

    /// Parses an API response body; returns nil when there is no usable
    /// `tag_name`. A missing or malformed `html_url` only loses the link,
    /// it does not discard the tag.
    static func parse(data: Data) -> GitHubLatestRelease? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = object["tag_name"] as? String, !tag.isEmpty else { return nil }
        // The manual fallback can open GitHub releases, not arbitrary URL schemes.
        let html = (object["html_url"] as? String).flatMap(URL.init(string:))
        let releaseURL = html.flatMap { url in
            url.scheme == "https" && url.host == "github.com" &&
                url.path.hasPrefix("/furthurr/FaroFur/releases/tag/") ? url : nil
        }
        return GitHubLatestRelease(tagName: tag, htmlURL: releaseURL)
    }
}

enum UpdateCheckOutcome: Equatable, Sendable {
    case upToDate
    case updateAvailable(tagName: String, releaseURL: URL?)
    case failed
}

/// Thin, injectable network adapter. Production uses GitHub's public API;
/// tests substitute a stub, so they never touch the network.
protocol LatestReleaseFetching: Sendable {
    func fetchLatestRelease() async throws -> GitHubLatestRelease
}

/// Pure decision based on an already-fetched release. Unparseable versions
/// on either side yield `.failed` (conservative: no false update, no false
/// "up to date").
struct UpdateChecker {
    var fetcher: any LatestReleaseFetching

    init(fetcher: any LatestReleaseFetching = GitHubLatestReleaseFetcher()) {
        self.fetcher = fetcher
    }

    func check(currentVersion: String) async -> UpdateCheckOutcome {
        do {
            let release = try await fetcher.fetchLatestRelease()
            return Self.outcome(currentVersion: currentVersion, release: release)
        } catch {
            return .failed
        }
    }

    static func outcome(currentVersion: String, release: GitHubLatestRelease) -> UpdateCheckOutcome {
        guard let current = SemanticVersion(string: currentVersion),
              let latest = SemanticVersion(string: release.tagName) else {
            return .failed
        }
        guard latest > current else { return .upToDate }
        return .updateAvailable(tagName: release.tagName, releaseURL: release.htmlURL)
    }
}

struct GitHubLatestReleaseFetcher: LatestReleaseFetching {
    /// Public endpoint, no token or secret. Used only on demand.
    static let endpoint = URL(string: "https://api.github.com/repos/furthurr/FaroFur/releases/latest")!

    var session: URLSession = .shared

    enum FetchError: Error, Equatable, Sendable {
        case httpStatus(Int)
        case malformedResponse
    }

    func fetchLatestRelease() async throws -> GitHubLatestRelease {
        var request = URLRequest(url: Self.endpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("FaroFur", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FetchError.malformedResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw FetchError.httpStatus(http.statusCode)
        }
        guard let release = GitHubLatestRelease.parse(data: data) else {
            throw FetchError.malformedResponse
        }
        return release
    }
}
