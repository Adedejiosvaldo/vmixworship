import Foundation
import Testing
@testable import AetherCast

@Suite("Updates", .serialized)
@MainActor
struct UpdateTests {
    static let release: [String: Any] = [
        "tag_name": "v1.3.0", "html_url": "https://github.com/Adedejiosvaldo/vmixworship/releases/tag/v1.3.0",
        "draft": false, "prerelease": false, "body": "Notes",
        "assets": [
            ["name": "AetherCast-Mac.dmg", "browser_download_url": "https://example.com/AetherCast-Mac.dmg"],
            ["name": "AetherCast-Studio-1.3.0-Windows-x64.msi", "browser_download_url": "https://example.com/win.msi"],
            ["name": "AetherCast-Studio-1.3.0-macOS-AppleSilicon.dmg", "browser_download_url": "https://example.com/mac-1.3.0.dmg"],
        ],
    ]

    func serve(_ json: [String: Any], status: Int = 200) {
        let data = try! JSONSerialization.data(withJSONObject: json)
        UpdateChecker.fetch = { request in
            #expect(request.url == UpdateChecker.latestURL)
            return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test("Version numbers compare as numbers")
    func versions() {
        #expect(UpdateChecker.isNewer("1.10.0", than: "1.9.2"))
        #expect(UpdateChecker.isNewer("1.2.1", than: "1.2"))
        #expect(!UpdateChecker.isNewer("1.2.0", than: "1.2"))
        #expect(!UpdateChecker.isNewer("1.1.9", than: "1.2.0"))
        #expect(!UpdateChecker.isNewer("1.3.0-beta", than: "1.3.0"))
        #expect(UpdateChecker.isNewer("1.3.0", than: "1.3.0-staging.12"))
        #expect(!UpdateChecker.isNewer("1.2.0", than: "1.3.0-staging.12"))
    }

    @Test("Reads GitHub's release and picks the Mac download")
    func parse() throws {
        let release = try #require(UpdateChecker.parse(JSONSerialization.data(withJSONObject: Self.release)))
        #expect(release.version == "1.3.0")
        #expect(release.downloadURL?.absoluteString == "https://example.com/mac-1.3.0.dmg")
        var draft = Self.release; draft["prerelease"] = true
        #expect(UpdateChecker.parse(try JSONSerialization.data(withJSONObject: draft)) == nil)
    }

    @Test("A new version is announced, but held back until nothing is live")
    func announcing() async {
        let saved = UpdateChecker.fetch
        defer { UpdateChecker.fetch = saved }
        serve(Self.release)
        let checker = UpdateChecker(currentVersion: "1.2.0")
        var told: [String] = []
        checker.announce = { told.append($0) }
        var live = true
        checker.isLive = { live }

        await checker.check(announce: true)
        #expect(told.isEmpty)
        if case .available(let r) = checker.status { #expect(r.version == "1.3.0") } else { Issue.record("not available: \(checker.status)") }
        checker.tick()
        #expect(told.isEmpty) // still live
        live = false
        checker.tick()
        #expect(told == ["AetherCast 1.3.0 is available. Settings → General → Updates."])
        checker.tick()
        #expect(told.count == 1) // once only
    }

    @Test("Up to date, offline, and development builds")
    func otherOutcomes() async {
        let saved = UpdateChecker.fetch
        defer { UpdateChecker.fetch = saved }
        serve(Self.release)
        let same = UpdateChecker(currentVersion: "1.3.0")
        await same.check()
        #expect(same.status == .upToDate)

        UpdateChecker.fetch = { _ in throw URLError(.notConnectedToInternet) }
        let offline = UpdateChecker(currentVersion: "1.2.0")
        await offline.check()
        #expect(offline.status == .failed("Couldn't reach GitHub. Check the internet connection."))

        serve(Self.release)
        let dev = UpdateChecker(currentVersion: nil)
        await dev.check(announce: true)
        #expect(dev.status == .upToDate) // a development build never nags
    }
}
