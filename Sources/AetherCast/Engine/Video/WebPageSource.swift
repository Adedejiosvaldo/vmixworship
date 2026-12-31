import AppKit
import CoreMedia
import ScreenCaptureKit
import WebKit

/// One web page or live stream, opened once. The tile, Preview, Program, the projector, the
/// stream and recordings all share its picture, so a live stream is only downloaded once.
///
/// The page lives in a window behind the desktop. "Open Page" brings that window forward, to
/// answer a cookie question, sign in or skip an ad. While it's open, Program holds the last
/// picture, so the congregation never sees the page being set up.
@MainActor
final class WebPageSource: NSObject {
    enum State: Equatable { case loading, playing, page, waiting, failed(String) }

    let source = FrameSource()
    let link: String
    private(set) var state = State.loading
    private(set) var isOpen = false
    /// YouTube is showing an ad, which the congregation would see too.
    private(set) var isAd = false
    /// Sound plays from this Mac, and only while the page is live.
    var isHeard = false { didSet { if isHeard != oldValue { check() } } }

    private static let size = NSSize(width: 1920, height: 1080)
    private let window: NSWindow
    private let web: WKWebView
    private var capture: WindowCapture?
    private var timer: Timer?
    private var openedAt = Date()
    private var movedAt = Date()
    private var lastTime = -1.0
    private var isStopped = false

    init(link: String, name: String) {
        self.link = link
        let settings = WKWebViewConfiguration()
        settings.mediaTypesRequiringUserActionForPlayback = []
        // Sites and cookie answers are remembered, so each question is only asked once.
        settings.websiteDataStore = AppStorageLocation.isRunningTests ? .nonPersistent() : .default()
        settings.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: NSRect(origin: .zero, size: Self.size), configuration: settings)
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        // Without this WebKit stops drawing a page nobody can see.
        if web.responds(to: NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")) {
            web.setValue(false, forKey: "windowOcclusionDetectionEnabled")
        }
        window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        web.navigationDelegate = self
        web.uiDelegate = self
        window.title = name
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.backgroundColor = .black
        window.contentView = web
        window.delegate = self
        hide()
        reload()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        startCapture()
    }

    /// The address to open. A YouTube link goes to the video's own page: many churches turn off
    /// playing on other sites, which stops YouTube's embedded player.
    nonisolated static func address(for link: String) -> URL? {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = YouTubeURLParser.extractVideoId(from: link) { return YouTubeURLParser.watchURL(for: id) }
        return URL(string: link)
    }

    func reload() {
        openedAt = Date()
        movedAt = Date()
        lastTime = -1
        state = .loading
        guard let url = Self.address(for: link) else { state = .failed("That link doesn't work"); return }
        web.load(URLRequest(url: url))
        if capture?.isStopped != false { startCapture() }
    }

    func close() {
        isStopped = true
        timer?.invalidate()
        capture?.stop()
        web.stopLoading()
        web.loadHTMLString("", baseURL: nil) // stops its sound at once
        window.delegate = nil
        window.orderOut(nil)
    }

    // MARK: The page's window

    func open() {
        isOpen = true
        capture?.isPaused = true
        window.level = .normal
        window.collectionBehavior = []
        window.ignoresMouseEvents = false
        window.styleMask = [.titled, .closable, .resizable]
        window.setContentSize(NSSize(width: 1100, height: 700))
        window.center()
        check()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func hide() {
        isOpen = false
        window.styleMask = .borderless
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.setFrame(NSRect(origin: NSScreen.screens.first?.frame.origin ?? .zero, size: Self.size), display: true)
        if !AppStorageLocation.isRunningTests { window.orderFrontRegardless() }
        openedAt = Date()
        movedAt = Date()
        // Give the page a moment to fill the window again before it's shown.
        Task { [weak self] in
            self?.check()
            try? await Task.sleep(for: .milliseconds(600))
            guard let self, !self.isOpen else { return }
            self.capture?.isPaused = false
        }
    }

    // MARK: Watching the page

    private func check() {
        guard !isStopped else { return }
        if capture?.isStopped == true { startCapture() }
        let call = "window.__aethercast ? window.__aethercast(\(!isOpen), \(isOpen || isHeard)) : null"
        web.evaluateJavaScript(call) { [weak self] result, _ in
            // -1: no video on the page. Otherwise where the video has got to.
            let answer = (result as? [NSNumber])?.map(\.doubleValue)
            MainActor.assumeIsolated {
                self?.isAd = answer?.last == 1
                self?.update(time: answer?.first)
            }
        }
    }

    private func update(time: Double?) {
        if case .failed = state { return }
        let now = Date()
        // A page that keeps pausing its video creeps forward a little: that isn't playing.
        if let time, time >= 0, abs(time - lastTime) > 0.3 {
            if lastTime >= 0 { state = .playing }
            lastTime = time
            movedAt = now
        }
        state = Self.state(after: state, hasVideo: time.map { $0 >= 0 }, expectsVideo: YouTubeURLParser.extractVideoId(from: link) != nil,
                           stillFor: now.timeIntervalSince(movedAt), openFor: now.timeIntervalSince(openedAt))
    }

    /// `hasVideo` is nil while the page can't answer yet.
    nonisolated static func state(after old: State, hasVideo: Bool?, expectsVideo: Bool, stillFor: Double, openFor: Double) -> State {
        if hasVideo == true, stillFor < 6 { return old == .playing ? .playing : .loading }
        if openFor < 12 { return old == .playing ? .playing : .loading }
        if hasVideo == true || expectsVideo { return .waiting }
        return hasVideo == false ? .page : .waiting // an ordinary page is fine without a video
    }

    /// Why there's no moving picture, or nil when all is well.
    var problem: String? {
        if isOpen { return "Page open. Close it to show the picture." }
        switch state {
        case .waiting: return "The page needs you"
        case .failed(let why): return why
        case .playing where isAd: return "YouTube ad playing"
        default: return nil
        }
    }

    // MARK: Taking its picture

    private func startCapture() {
        guard !AppStorageLocation.isRunningTests, !isStopped else { return }
        capture?.stop()
        let new = WindowCapture(source: source, size: Self.size)
        new.isPaused = isOpen
        capture = new
        new.start(windowID: CGWindowID(window.windowNumber), web: web)
    }

    /// Fills the window with the page's video, keeps it going, and reports where it has got to.
    /// The rest of the page is hidden, not removed, so "Open Page" can bring it back.
    private static let script = """
    (() => {
      const css = document.createElement('style');
      // Marks are attributes, because pages like YouTube rewrite their classes as they load.
      css.textContent = `
        html[data-ac-full], html[data-ac-full] body { overflow: hidden !important; background: #000 !important; }
        html[data-ac-full] body * { visibility: hidden !important; }
        html[data-ac-full] [data-ac-up] { transform: none !important; filter: none !important; contain: none !important; perspective: none !important; clip-path: none !important; overflow: visible !important; opacity: 1 !important; }
        html[data-ac-full] [data-ac-pick], html[data-ac-full] [data-ac-pick] * { visibility: visible !important; }
        html[data-ac-full] [data-ac-pick], html[data-ac-full] [data-ac-pick] video { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; max-width: none !important; max-height: none !important; margin: 0 !important; transform: none !important; border: 0 !important; border-radius: 0 !important; background: #000 !important; object-fit: contain !important; }
        html[data-ac-full] [data-ac-pick] { z-index: 2147483647 !important; }
        html[data-ac-full] .html5-video-container { transform: none !important; }
        html[data-ac-full] :is(.ytp-chrome-top, .ytp-chrome-bottom, .ytp-gradient-top, .ytp-gradient-bottom, .ytp-pause-overlay, .ytp-spinner) { display: none !important; }`;
      const area = (e) => { const r = e.getBoundingClientRect(); return r.width * r.height; };
      const biggest = (what) => [...document.querySelectorAll(what)].filter((e) => area(e) > 20000).sort((a, b) => area(b) - area(a))[0];
      const pickOf = () => document.querySelector('[data-ac-pick]');
      const clear = () => document.querySelectorAll('[data-ac-pick], [data-ac-up]').forEach((e) => { e.removeAttribute('data-ac-pick'); e.removeAttribute('data-ac-up'); });
      window.__aethercast = (full, heard) => {
        if (!css.isConnected) document.documentElement.append(css);
        const root = document.documentElement;
        for (const m of document.querySelectorAll('video, audio')) if (m.muted === heard) m.muted = !heard;
        if (!full) {
          root.removeAttribute('data-ac-full');
          clear();
        } else {
          let pick = pickOf();
          if (!pick) {
            const found = biggest('video') || biggest('iframe');
            pick = found?.closest('#movie_player') || found;
            pick?.setAttribute('data-ac-pick', '');
            if (pick) root.setAttribute('data-ac-full', '');
          }
          // Every time, because the page can move its player somewhere else.
          for (let e = pick?.parentElement; e && e !== document.body; e = e.parentElement) if (!e.hasAttribute('data-ac-up')) e.setAttribute('data-ac-up', '');
        }
        const video = pickOf()?.querySelector('video') || document.querySelector('video[data-ac-pick]') || biggest('video') || document.querySelector('video');
        if (full && video?.paused && !video.ended) video.play().catch(() => {});
        return [video ? video.currentTime : -1, document.querySelector('#movie_player.ad-showing') ? 1 : 0];
      };
    })();
    """
}

extension WebPageSource: WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { check() }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let code = (error as NSError).code
        guard code != NSURLErrorCancelled else { return }
        state = .failed(code == NSURLErrorNotConnectedToInternet ? "No internet" : "The page didn't open")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { reload() }

    /// A sign-in that wants a new window opens in this one.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if isOpen { webView.load(action.request) }
        return nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}

/// Takes the picture of one of AetherCast's own windows. From macOS 14.4 an app may do that
/// without the screen recording permission; before then the page is photographed instead,
/// which is less smooth.
private final class WindowCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let source: FrameSource
    private let size: NSSize
    private let lock = NSLock()
    private var stream: SCStream?
    private var stopped = false, paused = false

    init(source: FrameSource, size: NSSize) {
        self.source = source
        self.size = size
    }

    var isStopped: Bool { lock.withLock { stopped } }
    var isPaused: Bool {
        get { lock.withLock { paused } }
        set { lock.withLock { paused = newValue } }
    }

    @MainActor func start(windowID: CGWindowID, web: WKWebView) {
        Task { @MainActor [weak self, weak web] in
            if #available(macOS 14.4, *) {
                do { try await self?.stream(windowID); return } catch {}
            }
            let settings = WKSnapshotConfiguration()
            settings.afterScreenUpdates = false
            while let self, let web, !self.isStopped {
                if !self.isPaused, let picture = try? await web.takeSnapshot(configuration: settings),
                   let image = picture.cgImage(forProposedRect: nil, context: nil, hints: nil), !self.isPaused {
                    self.source.update(image)
                }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    @available(macOS 14.4, *)
    private func stream(_ windowID: CGWindowID) async throws {
        let content = try await SCShareableContent.currentProcess
        guard let window = content.windows.first(where: { $0.windowID == windowID }) else { throw CocoaError(.featureUnsupported) }
        let settings = SCStreamConfiguration()
        settings.width = Int(size.width)
        settings.height = Int(size.height)
        settings.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        settings.pixelFormat = kCVPixelFormatType_32BGRA
        settings.showsCursor = false
        settings.queueDepth = 4
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: settings, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "aethercast.web", qos: .userInteractive))
        try await stream.startCapture()
        let isWanted = lock.withLock {
            if !stopped { self.stream = stream }
            return !stopped
        }
        if !isWanted { try? await stream.stopCapture() }
    }

    func stop() {
        let stream = lock.withLock {
            defer { self.stream = nil }
            stopped = true
            return self.stream
        }
        Task { try? await stream?.stopCapture() }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { lock.withLock { stopped = true; self.stream = nil } }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid, !isPaused,
              let details = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let status = details.first?[.status] as? Int, SCFrameStatus(rawValue: status) == .complete,
              let picture = CMSampleBufferGetImageBuffer(sample) else { return }
        source.update(picture)
    }
}
