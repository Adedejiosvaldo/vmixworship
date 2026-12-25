import Foundation
import AVFoundation
import CoreImage
import AppKit

/// A short animated transition: the clip plays over the change, and the picture underneath
/// switches at its midpoint. Frames are decoded once into memory, so Program, the stream and the
/// T-bar all show the same frame for the same position. Clips with transparency (ProRes 4444,
/// HEVC with alpha) let the pictures show through.
public final class StingerClip: @unchecked Sendable {
    public static let shared = StingerClip()

    /// Up to 4 seconds at the clip's rate, 1280 wide: about 300 MB at most, freed when it changes.
    static let maxSeconds = 4.0
    static let width = 1280.0

    private let lock = NSLock()
    private var frames: [CGImage] = []
    private var loadedURL: URL?
    private var clipDuration: Double = 0
    /// Where the picture underneath changes, as a share of the clip (0.5 = halfway).
    public var cutPoint: Double = 0.5

    public var isReady: Bool { lock.withLock { !frames.isEmpty } }
    public var url: URL? { lock.withLock { loadedURL } }
    /// The clip's length, which Auto uses for a stinger.
    public var durationMs: Double? { lock.withLock { frames.isEmpty ? nil : clipDuration * 1000 } }

    /// The frame for a point in the transition (0...1).
    public func frame(at progress: Double) -> CGImage? {
        lock.withLock {
            guard !frames.isEmpty else { return nil }
            let index = Int((min(1, max(0, progress)) * Double(frames.count - 1)).rounded())
            return frames[index]
        }
    }

    func setFramesForTesting(_ images: [CGImage], duration: Double) {
        lock.withLock { frames = images; clipDuration = duration }
    }

    public func clear() {
        lock.withLock { frames = []; loadedURL = nil; clipDuration = 0 }
    }

    /// Decodes the clip. Throws if it can't be read or has no picture.
    public func load(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.noPicture }
        let duration = min(Self.maxSeconds, try await asset.load(.duration).seconds)
        let size = try await track.load(.naturalSize)
        let scale = min(1, Self.width / max(1, size.width))
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width * scale),
            kCVPixelBufferHeightKey as String: Int(size.height * scale),
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? Failure.noPicture }
        let context = CIContext()
        var decoded: [CGImage] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            let image = CIImage(cvPixelBuffer: pixels)
            if let cg = context.createCGImage(image, from: image.extent, format: .BGRA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) {
                decoded.append(cg)
            }
        }
        guard !decoded.isEmpty else { throw reader.error ?? Failure.noPicture }
        lock.withLock {
            frames = decoded
            loadedURL = url
            clipDuration = duration
        }
    }

    enum Failure: LocalizedError {
        case noPicture
        var errorDescription: String? { "That file has no video AetherCast can use as a stinger." }
    }

    /// Program during a stinger: the outgoing picture until the cut point, then the incoming one,
    /// with the clip's frame on top. Nil without a clip.
    func composite(outgoing: CIImage, incoming: CIImage, progress: Double, size: CGSize) -> CIImage? {
        guard let frame = frame(at: progress) else { return nil }
        let base = progress < cutPoint ? outgoing : incoming
        let overlay = CIImage(cgImage: frame)
        let fitted = overlay.transformed(by: CGAffineTransform(scaleX: size.width / overlay.extent.width,
                                                               y: size.height / overlay.extent.height))
        return fitted.composited(over: base)
    }
}

extension StingerClip {
    /// Asks for a clip and loads it. Remembers it for next time.
    @MainActor
    public static func chooseWithPanel() async {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.message = "Choose a short stinger video (ProRes 4444 or HEVC with transparency works best)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        await use(url)
    }

    @MainActor
    public static func use(_ url: URL) async {
        do {
            try await shared.load(url)
            UserDefaults.standard.set(url.path, forKey: "stinger.path")
            AppState.shared.transition.type = .stinger
        } catch {
            AppState.shared.showNotice(OperatorNotice(message: error.localizedDescription))
        }
    }

    /// Loads the clip chosen last time, if it's still there.
    @MainActor
    public static func restore() {
        guard let path = UserDefaults.standard.string(forKey: "stinger.path"), FileManager.default.fileExists(atPath: path) else { return }
        Task { try? await shared.load(URL(fileURLWithPath: path)) }
    }

    @MainActor
    public static func forget() {
        shared.clear()
        UserDefaults.standard.removeObject(forKey: "stinger.path")
        if AppState.shared.transition.type == .stinger { AppState.shared.transition.type = .fade }
    }
}
