import Foundation
import AppKit

/// Looks for a newer AetherCast on the project's GitHub releases. It only tells the operator and
/// opens the download; it never installs anything, and never interrupts a service.
///
/// Installing updates automatically (Sparkle) needs the app signed with an Apple Developer ID and
/// an update-signing key, so it waits until those exist.
@MainActor
public final class UpdateChecker: ObservableObject {
    public static let shared = UpdateChecker()

    public struct Release: Equatable, Sendable {
        public let version: String
        public let pageURL: URL
        public let downloadURL: URL?
        public let notes: String
    }

    public enum Status: Equatable {
        case idle, checking, upToDate, available(Release), failed(String)
    }

    @Published public private(set) var status: Status = .idle
    @Published public var checksAutomatically: Bool {
        didSet { UserDefaults.standard.set(checksAutomatically, forKey: "updates.automatic") }
    }
    @Published public private(set) var lastChecked: Date?

    nonisolated static let latestURL = URL(string: "https://api.github.com/repos/Adedejiosvaldo/vmixworship/releases/latest")!
    nonisolated(unsafe) static var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    /// This build's version, or nil for a development build (which never nags).
    let currentVersion: String?
    /// True while a service is running: streaming, recording or slides on screen.
    var isLive: () -> Bool = {
        let app = AppState.shared
        return app.broadcast.isStreamOn || app.broadcast.isRecording || app.fusion.activeSlide != nil
    }
    /// How the operator is told.
    var announce: (String) -> Void = { AppState.shared.showNotice(OperatorNotice(message: $0)) }
    private(set) var pendingNotice: Release?
    private var timer: Timer?

    init(currentVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) {
        self.currentVersion = currentVersion
        checksAutomatically = UserDefaults.standard.object(forKey: "updates.automatic") as? Bool ?? true
    }

    /// Once a minute after launch, then once a day.
    public func startAutomaticChecks() {
        guard currentVersion != nil, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    static func message(_ release: Release) -> String {
        "AetherCast \(release.version) is available. Settings → General → Updates."
    }

    func tick() {
        // Tell the operator once the service is over.
        if let release = pendingNotice, !isLive() {
            pendingNotice = nil
            announce(Self.message(release))
        }
        guard checksAutomatically, !isLive() else { return }
        if let lastChecked, Date().timeIntervalSince(lastChecked) < 24 * 3600 { return }
        Task { await check(announce: true) }
    }

    /// Checks now. `announce` shows a notice when there's something new (held back while live).
    public func check(announce: Bool = false) async {
        status = .checking
        var request = URLRequest(url: Self.latestURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AetherCast", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        do {
            let (data, response) = try await Self.fetch(request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let release = Self.parse(data) else {
                status = .failed("GitHub didn't answer as expected. Try again later.")
                return
            }
            lastChecked = Date()
            if let current = currentVersion, Self.isNewer(release.version, than: current) {
                status = .available(release)
                if announce {
                    if isLive() { pendingNotice = release }
                    else { self.announce(Self.message(release)) }
                }
            } else {
                status = .upToDate
            }
        } catch {
            status = .failed("Couldn't reach GitHub. Check the internet connection.")
        }
    }

    /// Opens the Mac download in the browser.
    public func download(_ release: Release) {
        NSWorkspace.shared.open(release.downloadURL ?? release.pageURL)
    }

    nonisolated static func parse(_ data: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = (json["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        if json["draft"] as? Bool == true || json["prerelease"] as? Bool == true { return nil }
        let assets = (json["assets"] as? [[String: Any]]) ?? []
        let dmgs = assets.compactMap { asset -> (String, URL)? in
            guard let name = asset["name"] as? String, name.lowercased().hasSuffix(".dmg"),
                  let url = (asset["browser_download_url"] as? String).flatMap(URL.init(string:)) else { return nil }
            return (name, url)
        }
        // The versioned Mac build first, then any Mac disk image.
        let mac = dmgs.first { $0.0.localizedCaseInsensitiveContains("macos") } ?? dmgs.first { $0.0.localizedCaseInsensitiveContains("mac") }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Release(version: version, pageURL: page, downloadURL: mac?.1, notes: json["body"] as? String ?? "")
    }

    /// Compares dotted version numbers: 1.10.0 is newer than 1.9.2.
    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            v.split(separator: "-").first.map { $0.split(separator: ".").map { Int($0) ?? 0 } } ?? []
        }
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        // 1.3.0 follows its own test versions, such as 1.3.0-staging.12.
        return current.contains("-") && !candidate.contains("-")
    }
}
