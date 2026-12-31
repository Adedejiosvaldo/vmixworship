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
    /// What each player was opened from, and its end-of-video observer, so it can be released.
    private var sources: [String: URL] = [:]
    private var endObservers: [String: NSObjectProtocol] = [:]
    /// Sound connections for slide videos, by player key.
    private var slideAudioKeys: [String: UUID] = [:]
    private let ciContext = CIContext()
    private var onAir: Set<UUID> = []
    private var nonLooping: Set<UUID> = []

    // MARK: Video inputs: wait at the start, play on air, rewind when they come off.

    public struct Status: Equatable, Sendable {
        public var time: Double = 0
        public var duration: Double = 0
        public var isPlaying = false
        public var remaining: Double { max(0, duration - time) }
    }

    public func status(for id: UUID) -> Status {
        guard let player = players[id.uuidString] else { return Status() }
        let time = player.currentTime().seconds
        let duration = player.currentItem?.duration.seconds ?? 0
        return Status(time: time.isFinite ? max(0, time) : 0,
                      duration: duration.isFinite ? duration : 0,
                      isPlaying: player.rate != 0)
    }

    /// Plays inputs that just came on air and stops and rewinds ones that left.
    /// A video cued or already playing in Preview carries on from where it is.
    public func setOnAir(_ ids: Set<UUID>) {
        guard ids != onAir else { return }
        let started = ids.subtracting(onAir), stopped = onAir.subtracting(ids)
        onAir = ids
        for id in started { play(id) }
        for id in stopped {
            players[id.uuidString]?.pause()
            seek(id, to: 0)
        }
    }

    public func setNonLooping(_ ids: Set<UUID>) { nonLooping = ids }

    public func play(_ id: UUID) {
        guard let player = players[id.uuidString] else { return }
        let now = status(for: id)
        if now.duration > 0 && now.remaining < 0.05 { seek(id, to: 0) }
        player.play()
    }

    public func togglePlay(_ id: UUID) {
        if status(for: id).isPlaying { players[id.uuidString]?.pause() } else { play(id) }
    }

    public func seek(_ id: UUID, to seconds: Double) {
        players[id.uuidString]?.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600),
                                     toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Starts from the first frame, loading the video if it hasn't been shown yet.
    public func playFromStart(_ id: UUID, url: URL?) {
        guard let player = player(for: id, url: url) else { return }
        seek(id, to: 0)
        player.play()
    }

    private func reachedEnd(key: String) {
        guard let player = players[key] else { return }
        if let id = UUID(uuidString: key), nonLooping.contains(id) {
            player.pause() // holds the last frame
        } else {
            player.seek(to: .zero)
            player.play()
        }
    }
    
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
            // An input pointed at a different file gets a new player.
            guard let url, let source = sources[inputId], source != url else { return existing }
            release(inputId)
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
        
        sources[inputId] = fileURL
        endObservers[inputId] = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reachedEnd(key: inputId) }
        }
        
        // Slide backgrounds always run. Inputs wait on their first frame until they are on air.
        let id = UUID(uuidString: inputId)
        if id == nil || onAir.contains(id!) { player.play() }
        players[inputId] = player
        if !muted, let id {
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
        sources[key] = url
        slideAudioKeys[key] = AudioMixerEngine.shared.attachSlideVideoAudio(item: item)
        return player
    }

    // MARK: Releasing

    /// Opens an input's video file again, for one that was moved back or on a drive that came loose.
    public func reload(_ id: UUID) { release(id.uuidString) }

    /// Number of loaded videos, for tests.
    var loadedCount: Int { players.count }

    /// Lets go of videos nothing uses any more: removed inputs, and slide backgrounds and
    /// slide videos no longer in the service. Anything on screen is kept.
    public func release(keepingInputs inputs: [UUID: URL?], media: Set<URL>) {
        for key in Array(players.keys) {
            if let id = UUID(uuidString: key) {
                if let url = inputs[id], url == sources[key] || url == nil { continue }
                if onAir.contains(id), inputs[id] != nil { continue }
            } else if let source = sources[key], media.contains(source) {
                continue
            }
            release(key)
        }
    }

    private func release(_ key: String) {
        players[key]?.pause()
        players[key]?.replaceCurrentItem(with: nil)
        players[key] = nil
        videoOutputs[key] = nil
        lastFrames[key] = nil
        sources[key] = nil
        if let observer = endObservers.removeValue(forKey: key) { NotificationCenter.default.removeObserver(observer) }
        if let tap = slideAudioKeys.removeValue(forKey: key) { AudioMixerEngine.shared.detachSlideVideoAudio(key: tap) }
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
