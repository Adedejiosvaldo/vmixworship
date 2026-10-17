import SwiftUI
import WebKit

/// Native WebKit player view that renders YouTube videos and web video streams chromeless in full-frame 16:9 widescreen.
public struct WebVideoPlayerView: NSViewRepresentable {
    public let urlString: String?
    public var isMuted: Bool = false
    public var isPlaying: Bool = true
    
    public init(urlString: String?, isMuted: Bool = false, isPlaying: Bool = true) {
        self.urlString = urlString
        self.isMuted = isMuted
        self.isPlaying = isPlaying
    }
    
    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    public func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsAirPlayForMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        
        let preferences = WKWebpagePreferences()
        preferences.allowsContentJavaScript = true
        configuration.defaultWebpagePreferences = preferences
        
        // Inject CSS to hide all YouTube page chrome (header, sidebar, recommendations, comments)
        // and pin the video player to fill 100vw x 100vh cleanly in 16:9 widescreen.
        let userContentController = WKUserContentController()
        let cleanPlayerCSS = """
        #masthead-container, ytd-masthead, #masthead,
        #secondary, #below, #comments, ytd-merch-shelf-renderer,
        #chat-container, tp-yt-app-drawer, #guide,
        ytd-miniplayer, #related, .ytp-chrome-top,
        .ytp-show-cards-title, .branding-img-container,
        #voice-search-button, #chips, ytd-feed-filter-chip-bar-renderer,
        ytd-watch-next-secondary-results-renderer {
            display: none !important;
        }

        html, body {
            overflow: hidden !important;
            background: #000000 !important;
            margin: 0 !important;
            padding: 0 !important;
            width: 100vw !important;
            height: 100vh !important;
        }

        #player, #movie_player, #player-container, #full-bleed-container,
        .html5-video-player, video {
            position: fixed !important;
            top: 0 !important;
            left: 0 !important;
            width: 100vw !important;
            height: 100vh !important;
            max-width: 100vw !important;
            max-height: 100vh !important;
            z-index: 2147483647 !important;
            background: #000000 !important;
        }
        """
        
        let scriptSource = """
        (function() {
            var style = document.createElement('style');
            style.textContent = `\(cleanPlayerCSS)`;
            document.documentElement.appendChild(style);
        })();
        """
        let userScript = WKUserScript(source: scriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        userContentController.addUserScript(userScript)
        configuration.userContentController = userContentController
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground") // Transparent background
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        
        loadContent(in: webView, coordinator: context.coordinator)
        return webView
    }
    
    public func updateNSView(_ webView: WKWebView, context: Context) {
        let target = urlString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if context.coordinator.lastLoadedURL != target {
            loadContent(in: webView, coordinator: context.coordinator)
        }
    }
    
    private func loadContent(in webView: WKWebView, coordinator: Coordinator) {
        guard let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            coordinator.lastLoadedURL = ""
            webView.loadHTMLString(emptyHTML, baseURL: nil)
            return
        }
        
        coordinator.lastLoadedURL = raw
        
        if let videoId = YouTubeURLParser.extractVideoId(from: raw) {
            // Load direct watch URL so YouTube doesn't block playback with "Error code: 152 / EMBEDDER_IDENTITY_DENIED"
            if let watchURL = URL(string: "https://www.youtube.com/watch?v=\(videoId)") {
                var request = URLRequest(url: watchURL)
                request.setValue("https://www.youtube.com", forHTTPHeaderField: "Referer")
                webView.load(request)
            }
        } else if let validURL = URL(string: raw) {
            let lower = raw.lowercased()
            if lower.hasSuffix(".mp4") || lower.hasSuffix(".mov") || lower.hasSuffix(".m3u8") {
                let html = html5VideoEmbed(videoURL: raw, muted: isMuted)
                webView.loadHTMLString(html, baseURL: validURL)
            } else {
                let request = URLRequest(url: validURL)
                webView.load(request)
            }
        } else {
            webView.loadHTMLString(emptyHTML, baseURL: nil)
        }
    }
    
    private func html5VideoEmbed(videoURL: String, muted: Bool) -> String {
        let muteAttr = muted ? "muted" : ""
        return """
        <!DOCTYPE html>
        <html>
        <head>
          <meta charset="utf-8">
          <style>
            * { margin: 0; padding: 0; box-sizing: border-box; }
            html, body {
              width: 100vw;
              height: 100vh;
              background-color: #000;
              overflow: hidden;
              display: flex;
              align-items: center;
              justify-content: center;
            }
            video {
              width: 100%;
              height: 100%;
              object-fit: contain;
            }
          </style>
        </head>
        <body>
          <video src="\(videoURL)" autoplay playsinline controls \(muteAttr) loop></video>
        </body>
        </html>
        """
    }
    
    private var emptyHTML: String {
        """
        <!DOCTYPE html>
        <html>
        <head>
          <meta charset="utf-8">
          <style>
            html, body {
              width: 100vw;
              height: 100vh;
              background-color: #0b0d12;
              color: #7d8590;
              font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
              display: flex;
              flex-direction: column;
              align-items: center;
              justify-content: center;
              margin: 0;
              overflow: hidden;
            }
            h1 { font-size: 14px; font-weight: 600; color: #e6edf3; margin-bottom: 6px; }
            p { font-size: 11px; margin: 0; }
          </style>
        </head>
        <body>
          <h1>YouTube & Web Stream Ready</h1>
          <p>Configure a stream link in Input Settings</p>
        </body>
        </html>
        """
    }
    
    public final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: WebVideoPlayerView
        var lastLoadedURL: String = ""
        
        init(_ parent: WebVideoPlayerView) {
            self.parent = parent
        }
        
        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Apply autoplay and muted attributes once loaded
            let js = """
            var v = document.querySelector('video');
            if (v) {
                v.playsInline = true;
                if (\(parent.isMuted ? "true" : "false")) { v.muted = true; }
                if (v.paused) { v.play().catch(function(){}); }
            }
            """
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}
