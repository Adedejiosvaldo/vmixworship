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
        return player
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
    
    public func makeNSView(context: Context) -> AVPlayerNSView {
        AVPlayerNSView(player: player)
    }
    
    public func updateNSView(_ nsView: AVPlayerNSView, context: Context) {
        nsView.playerLayer?.player = player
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
