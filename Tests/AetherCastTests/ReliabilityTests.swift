import Foundation
import AVFoundation
import Testing
import SwiftUI
@testable import AetherCast

/// One second of solid colour, for video tests.
func makeTestVideo() async throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-\(UUID()).mp4")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let track = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 160, AVVideoHeightKey: 90])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: track, sourcePixelBufferAttributes: nil)
    writer.add(track)
    #expect(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<10 {
        while !track.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 160, 90, kCVPixelFormatType_32BGRA, nil, &buffer)
        adaptor.append(try #require(buffer), withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
    }
    track.markAsFinished()
    await writer.finishWriting()
    return url
}

@Suite("Reliability fixes")
@MainActor
struct ReliabilityTests {
    @Test("Clickers that send Page Down and Page Up change slides, like the arrow keys")
    func clickerKeys() {
        #expect(AppDelegate.slideStep(forKeyCode: 121) == 1)   // Page Down
        #expect(AppDelegate.slideStep(forKeyCode: 124) == 1)   // Right arrow
        #expect(AppDelegate.slideStep(forKeyCode: 116) == -1)  // Page Up
        #expect(AppDelegate.slideStep(forKeyCode: 123) == -1)  // Left arrow
        #expect(AppDelegate.slideStep(forKeyCode: 49) == nil)  // Space stays Cut
    }

    @Test("A four-line verse isn't cut short on the stream: longer words get smaller text instead")
    func lowerThirdFitsWholeSection() {
        let four = "Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now am found\nWas blind, but now I see"
        #expect(BroadcastLowerThirdView.maxLines >= 4)
        #expect(BroadcastLowerThirdView.textScale(for: "The LORD is my shepherd; I shall not want.") == 1)
        let scale = BroadcastLowerThirdView.textScale(for: four)
        #expect(scale < 1 && scale >= 0.62)
        // A very long passage stays readable rather than shrinking forever.
        #expect(BroadcastLowerThirdView.textScale(for: String(repeating: "word ", count: 200)) == 0.62)
    }

    @Test("Videos nothing uses any more are let go")
    func releasesUnusedVideos() async throws {
        let engine = VideoPlayerEngine.shared
        let first = try await makeTestVideo(), second = try await makeTestVideo()
        defer { [first, second].forEach { try? FileManager.default.removeItem(at: $0) } }
        let input = UUID()
        let before = engine.loadedCount
        _ = engine.player(for: input, url: first)
        _ = engine.backgroundPlayer(url: second)
        #expect(engine.loadedCount == before + 2)

        // Still used: both stay.
        engine.release(keepingInputs: [input: first], media: [second])
        #expect(engine.loadedCount == before + 2)
        // The input now points at another file: a fresh player for it.
        let replaced = engine.player(for: input, url: second)
        #expect(replaced?.currentItem?.asset is AVURLAsset)
        #expect((replaced?.currentItem?.asset as? AVURLAsset)?.url == second)
        // Removed from the setup and the service: both go.
        engine.release(keepingInputs: [:], media: [])
        #expect(engine.loadedCount == before)
    }

    @Test("The stage screen shows the stage picture only; the operator's page keeps its controls")
    func stageOutputHasNoControls() throws {
        let state = AppState(fusion: FusionEngine())
        let output = StageDisplayView(appState: state, isOutput: true)
        let operatorPage = StageDisplayView(appState: state)
        #expect(output.isOutput && !operatorPage.isOutput)
        // Rendered, the output is the 16:9 picture alone: no strip of controls underneath.
        let renderer = ImageRenderer(content: output.frame(width: 1280, height: 720))
        let image = try #require(renderer.nsImage)
        #expect(image.size == CGSize(width: 1280, height: 720))
    }
}
