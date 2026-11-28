import Foundation
import AVFoundation
import AppKit
import SwiftUI
import CoreImage
import QuartzCore

@MainActor
public final class VideoPlayerEngine: ObservableObject {
    public static let shared = VideoPlayerEngine()
    
    // Keyed by input id, or "background:<path>" for slide background videos.
    private var players: [String: AVPlayer] = [:]
    private var videoOutputs: [String: AVPlayerItemVideoOutput] = [:]
    private var lastFrames: [String: CGImage] = [:]
    private let ciContext = CIContext()
    
    public func player(for inputId: UUID, url: URL?) -> AVPlayer? {
        player(key: inputId.uuidString, url: url, muted: false)
    }
    
    /// Looping, muted player for a slide background video (shared by every slide using it).
    public func backgroundPlayer(url: URL) -> AVPlayer? {
        player(key: Self.backgroundKey(url), url: url, muted: true)
    }
    
    private static func backgroundKey(_ url: URL) -> String { "background:\(url.path)" }
    
    private func player(key inputId: String, url: URL?, muted: Bool) -> AVPlayer? {
        if let existing = players[inputId] {
            return existing
        }
        guard let fileURL = url else { return nil }
        
        let item = AVPlayerItem(url: fileURL)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        item.add(output)
        videoOutputs[inputId] = output
        let player = AVPlayer(playerItem: item)
        player.isMuted = muted
        player.actionAtItemEnd = .none
        
        // Loop video automatically
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak player] _ in
            player?.seek(to: .zero)
            player?.play()
        }
        
        player.play()
        players[inputId] = player
        if !muted, let id = UUID(uuidString: inputId) {
            AudioMixerEngine.shared.attachVideoAudio(inputID: id, item: item)
        }
        return player
    }
    
    // MARK: Slide videos ("feature" backgrounds): play once, with sound, when their slide goes live.
    
    private static func featureKey(_ url: URL) -> String { "feature:\(url.path)" }
    
    public func featurePlayer(url: URL) -> AVPlayer? {
        let key = Self.featureKey(url)
        if let existing = players[key] { return existing }
        let item = AVPlayerItem(url: url)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        item.add(output)
        videoOutputs[key] = output
        let player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause // holds the last frame
        players[key] = player
        AudioMixerEngine.shared.attachSlideVideoAudio(item: item)
        return player
    }
    
    /// Starts a slide video from the beginning.
    public func playFeature(url: URL) {
        guard let player = featurePlayer(url: url) else { return }
        player.seek(to: .zero)
        player.play()
    }
    
    public func stopFeature(url: URL) {
        players[Self.featureKey(url)]?.pause()
    }
    
    public func currentFeatureFrame(url: URL) -> CGImage? {
        currentFrame(key: Self.featureKey(url), url: url, muted: false)
    }
    
    /// Decoded-frame output of a video input, for the background compositor.
    /// `AVPlayerItemVideoOutput` is safe to read from any thread.
    public func videoOutput(for inputId: UUID, url: URL?) -> AVPlayerItemVideoOutput? {
        guard player(key: inputId.uuidString, url: url, muted: false) != nil else { return nil }
        return videoOutputs[inputId.uuidString]
    }
    
    /// Latest decoded frame of a video input, for off-screen (recording/streaming) rendering.
    public func currentFrame(for inputId: UUID, url: URL?) -> CGImage? {
        currentFrame(key: inputId.uuidString, url: url, muted: false)
    }
    
    public func currentBackgroundFrame(url: URL) -> CGImage? {
        currentFrame(key: Self.backgroundKey(url), url: url, muted: true)
    }
    
    private func currentFrame(key inputId: String, url: URL?, muted: Bool) -> CGImage? {
        guard player(key: inputId, url: url, muted: muted) != nil, let output = videoOutputs[inputId] else { return nil }
        let itemTime = output.itemTime(forHostTime: CACurrentMediaTime())
        if output.hasNewPixelBuffer(forItemTime: itemTime),
           let pixelBuffer = output.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil) {
            let image = CIImage(cvPixelBuffer: pixelBuffer)
            if let cgImage = ciContext.createCGImage(image, from: image.extent) {
                lastFrames[inputId] = cgImage
            }
        }
        return lastFrames[inputId]
    }
    
    public func pickVideoFile() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.movie, .video, .quickTimeMovie, .mpeg4Movie, .image]
        panel.prompt = "Select Video or Image"
        panel.title = "Load Media File into Switcher"
        
        if panel.runModal() == .OK {
            return panel.url
        }
        return nil
    }
}

public struct VideoFilePlayerRepresentable: NSViewRepresentable {
    public let player: AVPlayer
    public var fill = true
    
    public func makeNSView(context: Context) -> AVPlayerNSView {
        let view = AVPlayerNSView(player: player)
        view.playerLayer?.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        return view
    }
    
    public func updateNSView(_ nsView: AVPlayerNSView, context: Context) {
        nsView.playerLayer?.player = player
        nsView.playerLayer?.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }
}

public class AVPlayerNSView: NSView {
    public var playerLayer: AVPlayerLayer?
    
    public init(player: AVPlayer) {
        super.init(frame: .zero)
        wantsLayer = true
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        self.layer = layer
        self.playerLayer = layer
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    public override func layout() {
        super.layout()
        playerLayer?.frame = bounds
    }
}
