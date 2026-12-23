import Foundation
import XCTest

final class UpdateCheckTests: XCTestCase {
    func testInstalledVersionComesFromBundleMetadata() throws {
        let version = try XCTUnwrap(InstalledVersion(info: [
            "CFBundleShortVersionString": "0.2.1", "CFBundleVersion": "3"
        ]))
        XCTAssertEqual(version.number, "0.2.1")
        XCTAssertEqual(version.build, "3")
        XCTAssertNil(InstalledVersion(info: ["CFBundleVersion": "3"]))
        XCTAssertNil(InstalledVersion(info: ["CFBundleShortVersionString": "0.2.1"])?.build)
    }

    func testSignedChannelRequiresPublicKeyAndHTTPSFeed() {
        let feed = "https://updates.example.org/appcast.xml"
        let key = Data(repeating: 1, count: 32).base64EncodedString()
        XCTAssertTrue(SignedUpdateChannel.isConfigured(info: ["SUFeedURL": feed, "SUPublicEDKey": key]))
        XCTAssertFalse(SignedUpdateChannel.isConfigured(info: ["SUFeedURL": feed]))
        XCTAssertFalse(SignedUpdateChannel.isConfigured(info: ["SUFeedURL": feed, "SUPublicEDKey": "$(KEY)"]))
        XCTAssertFalse(SignedUpdateChannel.isConfigured(info: [
            "SUFeedURL": "http://updates.example.org/appcast.xml", "SUPublicEDKey": key
        ]))
    }

    func testVersionComparisonGreaterSmallerAndEqual() throws {
        let v010 = try XCTUnwrap(SemanticVersion(string: "0.1.0"))
        let v020 = try XCTUnwrap(SemanticVersion(string: "0.2.0"))
        let v021 = try XCTUnwrap(SemanticVersion(string: "0.2.1"))
        let v100 = try XCTUnwrap(SemanticVersion(string: "1.0.0"))

        XCTAssertGreaterThan(v020, v010)
        XCTAssertLessThan(v010, v020)
        XCTAssertGreaterThan(v021, v020)
        XCTAssertGreaterThan(v100, v021)
        XCTAssertEqual(v010, v010)
        XCTAssertFalse(v010 < v010)
        XCTAssertFalse(v020 < v010)
    }

    func testVersionComparisonIgnoresLeadingV() throws {
        XCTAssertEqual(
            try XCTUnwrap(SemanticVersion(string: "v0.2.0")),
            try XCTUnwrap(SemanticVersion(string: "0.2.0")))
        XCTAssertEqual(
            try XCTUnwrap(SemanticVersion(string: "V1.0.0")),
            try XCTUnwrap(SemanticVersion(string: "1.0.0")))
        XCTAssertGreaterThan(
            try XCTUnwrap(SemanticVersion(string: "v0.2.0")),
            try XCTUnwrap(SemanticVersion(string: "0.1.0")))
        // Missing components count as zero; build metadata is ignored.
        XCTAssertEqual(
            try XCTUnwrap(SemanticVersion(string: "1.0")),
            try XCTUnwrap(SemanticVersion(string: "v1.0.0+build.7")))
    }

    func testPrereleaseSuffixComparesConservatively() throws {
        let release100 = try XCTUnwrap(SemanticVersion(string: "1.0.0"))
        let rc1 = try XCTUnwrap(SemanticVersion(string: "1.0.0-rc.1"))
        let rc2 = try XCTUnwrap(SemanticVersion(string: "v1.0.0-rc.2"))
        let rc10 = try XCTUnwrap(SemanticVersion(string: "1.0.0-rc.10"))

        // SemVer: a prerelease is older than the release with the same core.
        XCTAssertLessThan(rc1, release100)
        XCTAssertGreaterThan(rc2, rc1)
        // Numeric identifiers compare numerically, not lexically.
        XCTAssertGreaterThan(rc10, rc2)
        // A newer core still wins over an older release.
        XCTAssertGreaterThan(rc1, try XCTUnwrap(SemanticVersion(string: "0.9.9")))
    }

    func testInvalidVersionsAreUnparseable() {
        for invalid in ["", "v", "a.b.c", "1..2", "1.0.0.0", "1.0.0-", "-rc.1"] {
            XCTAssertNil(SemanticVersion(string: invalid), invalid)
        }
    }

    func testParsesGitHubLatestReleaseJSON() throws {
        let json = """
        {
          "tag_name": "v0.2.0",
          "name": "FaroFur 0.2.0",
          "draft": false,
          "prerelease": false,
          "html_url": "https://github.com/furthurr/FaroFur/releases/tag/v0.2.0",
          "assets": []
        }
        """
        let release = try XCTUnwrap(GitHubLatestRelease.parse(data: Data(json.utf8)))
        XCTAssertEqual(release.tagName, "v0.2.0")
        XCTAssertEqual(release.htmlURL,
                       URL(string: "https://github.com/furthurr/FaroFur/releases/tag/v0.2.0"))
    }

    func testMalformedJSONHasNoRelease() {
        XCTAssertNil(GitHubLatestRelease.parse(data: Data(#"{"name":"x"}"#.utf8)))
        XCTAssertNil(GitHubLatestRelease.parse(data: Data("not json".utf8)))
    }

    func testManualFallbackDoesNotOpenUnofficialReleaseURL() throws {
        for url in ["file:///tmp/v0.2.0", "https://example.org/v0.2.0", "https://github.com/other/repo/releases/tag/v0.2.0"] {
            let json = try JSONSerialization.data(withJSONObject: ["tag_name": "v0.2.0", "html_url": url])
            let release = try XCTUnwrap(GitHubLatestRelease.parse(data: json))
            XCTAssertNil(release.htmlURL)
        }
    }

    func testNoUpdateWhenRemoteIsSameOrOlder() {
        let releaseURL = URL(string: "https://github.com/furthurr/FaroFur/releases/tag/v0.1.0")
        XCTAssertEqual(
            UpdateChecker.outcome(currentVersion: "0.1.0",
                                  release: .init(tagName: "v0.1.0", htmlURL: releaseURL)),
            .upToDate)
        XCTAssertEqual(
            UpdateChecker.outcome(currentVersion: "0.2.0",
                                  release: .init(tagName: "v0.1.0", htmlURL: releaseURL)),
            .upToDate)
    }

    func testUpdateAvailableWhenRemoteIsNewer() {
        let releaseURL = URL(string: "https://github.com/furthurr/FaroFur/releases/tag/v0.2.0")
        XCTAssertEqual(
            UpdateChecker.outcome(currentVersion: "0.1.0",
                                  release: .init(tagName: "v0.2.0", htmlURL: releaseURL)),
            .updateAvailable(tagName: "v0.2.0", releaseURL: releaseURL))
    }

    func testUnparseableRemoteVersionFailsInsteadOfClaimingUpdate() {
        XCTAssertEqual(
            UpdateChecker.outcome(currentVersion: "0.1.0",
                                  release: .init(tagName: "nonsense", htmlURL: nil)),
            .failed)
    }

    func testCheckerUsesInjectedFetcherWithoutNetwork() async {
        let releaseURL = URL(string: "https://github.com/furthurr/FaroFur/releases/tag/v0.2.0")
        let available = UpdateChecker(fetcher: StubLatestReleaseFetcher(
            result: .success(.init(tagName: "v0.2.0", htmlURL: releaseURL))))
        let outcome = await available.check(currentVersion: "0.1.0")
        XCTAssertEqual(outcome, .updateAvailable(tagName: "v0.2.0", releaseURL: releaseURL))

        let failing = UpdateChecker(fetcher: StubLatestReleaseFetcher(result: .failure(StubError())))
        let failedOutcome = await failing.check(currentVersion: "0.1.0")
        XCTAssertEqual(failedOutcome, .failed)
    }

    private struct StubLatestReleaseFetcher: LatestReleaseFetching {
        var result: Result<GitHubLatestRelease, StubError>

        func fetchLatestRelease() async throws -> GitHubLatestRelease {
            try result.get()
        }
    }

    private struct StubError: Error, Sendable {}
}
