import Foundation
import AVFoundation
import AppKit
import SwiftUI

@MainActor
public final class VideoPlayerEngine: ObservableObject {
    public static let shared = VideoPlayerEngine()
    
    private var players: [UUID: AVPlayer] = [:]
    
    public func player(for inputId: UUID, url: URL?) -> AVPlayer? {
        if let existing = players[inputId] {
            return existing
        }
        guard let fileURL = url else { return nil }
        
        let item = AVPlayerItem(url: fileURL)
        let player = AVPlayer(playerItem: item)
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
    
    public func pickVideoFile() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.movie, .video, .quickTimeMovie, .mpeg4Movie]
        panel.prompt = "Select Video File"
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
