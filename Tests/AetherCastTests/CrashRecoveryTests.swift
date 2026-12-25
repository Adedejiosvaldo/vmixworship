import Foundation
import AVFoundation
import Testing
@testable import AetherCast

@Suite("Crash recovery", .serialized)
@MainActor
struct CrashRecoveryTests {
    func temporaryFile(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("recovery-\(UUID()).\(ext)")
    }
    func item(_ title: String, slides: Int) -> ScheduleItem {
        ScheduleItem(title: title, subtitle: "", type: .song, slides: (1...slides).map { PresentationSlide(title: "Verse \($0)", bodyText: "Line \($0)") })
    }
    /// A saved and reloaded copy, as after a restart.
    func reloaded(_ session: LiveSession) throws -> LiveSession {
        try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(session))
    }

    @Test("The slide, camera, overlays, graphics and timer come back as they were")
    func roundTrip() throws {
        let song = item("Amazing Grace", slides: 3), next = item("Next", slides: 2)
        let cameras = [VideoInput(channelIndex: 1, name: "Cam 1", type: .colorBars), VideoInput(channelIndex: 2, name: "Pulpit", type: .colorBars)]
        var logo = Graphic.newQR(), strap = Graphic.newLowerThird()
        logo.isOnAir = true; strap.isOnAir = true

        let before = AppState(fusion: FusionEngine())
        before.fusion.loadSchedule([song, next])
        before.inputs = cameras
        before.graphics = [logo, strap]
        before.programInputIndex = 2
        before.previewInputIndex = 1
        before.toggleOverlay(before.overlays[0].id)
        before.fusion.selectSlide(item: song, slideIndex: 1)
        before.fusion.isTextCleared = true
        before.stageTimer = StageCountdownTimer(title: "Message", targetSeconds: 2400, elapsedSeconds: 600, isRunning: true)
        let now = Date()
        let session = try reloaded(before.liveSession(now: now))
        #expect(session.isWorthRestoring)
        #expect(session.summary.contains("Slide 2 of “Amazing Grace”") && session.summary.contains("“Pulpit” on Program"))

        // The setup itself is reopened first; then what was live is put back, 30 seconds later.
        let after = AppState(fusion: FusionEngine())
        after.fusion.loadSchedule([song, next])
        after.inputs = cameras
        logo.isOnAir = false; strap.isOnAir = false
        after.graphics = [logo, strap]
        after.clearAllOverlays()
        after.restore(session, now: now.addingTimeInterval(30))
        #expect(after.programInput?.name == "Pulpit" && after.previewInput?.name == "Cam 1")
        #expect(after.fusion.activeSlide?.title == "Verse 2" && after.fusion.isTextCleared)
        #expect(after.overlays[0].isActive)
        #expect(after.graphics.map(\.isOnAir) == [true, false]) // a strap that times out isn't repeated
        #expect(after.stageTimer.elapsedSeconds == 630 && after.stageTimer.isRunning)
        #expect(after.stageTimer.targetSeconds == 2400 && after.stageTimer.title == "Message")
        // The arrow keys carry on through the service.
        after.fusion.nextSlide(); after.fusion.nextSlide()
        #expect(after.fusion.activeItem?.title == "Next")
    }

    @Test("A verse that isn't in the service order, and a countdown, come back too")
    func unscheduled() throws {
        let before = AppState(fusion: FusionEngine())
        before.fusion.loadSchedule([])
        before.fusion.presentQuickScripture(verses: (16...18).map { ScriptureVerse(book: "John", chapter: 3, verse: $0, text: "v\($0)", translation: .kjv) }, startIndex: 1)
        var session = try reloaded(before.liveSession())
        session.slideStartedAt = Date().addingTimeInterval(-90)
        session.programInputID = nil
        session.programName = nil
        let after = AppState(fusion: FusionEngine())
        after.fusion.loadSchedule([])
        after.restore(session)
        #expect(after.fusion.activeSlide?.plainText == "v17")
        #expect(abs((after.fusion.activeSlideStartedAt ?? Date()).timeIntervalSinceNow + 90) < 2)
    }

    @Test("Only an unexpected, recent end with something live is offered back")
    func whenToOffer() {
        let url = temporaryFile("json")
        defer { try? FileManager.default.removeItem(at: url) }
        var live = LiveSession()
        live.item = item("Song", slides: 2)

        CrashRecovery(url: url).note(live) // …and the app dies here
        let next = CrashRecovery(url: url)
        #expect(next.interrupted()?.item?.title == "Song")
        #expect(next.interrupted(now: Date().addingTimeInterval(5 * 3600)) == nil) // another service
        next.note(live)
        next.finish() // a normal quit
        #expect(CrashRecovery(url: url).interrupted() == nil)
        // Nothing live: no note, and an old one is cleared.
        next.note(live)
        next.note(LiveSession())
        #expect(!FileManager.default.fileExists(atPath: url.path))
        // A damaged note is ignored.
        try? Data("{".utf8).write(to: url)
        #expect(next.interrupted() == nil)
    }

    @Test("A camera that's gone is named, not replaced by another")
    func missingCamera() {
        let app = AppState(fusion: FusionEngine())
        app.inputs = [VideoInput(channelIndex: 1, name: "Cam 1", type: .colorBars)]
        app.programInputIndex = 1
        var session = LiveSession()
        session.programInputID = UUID()
        session.programName = "Balcony"
        session.projectorScreen = "A projector that isn't here \(UUID())"
        app.restore(session)
        #expect(app.operatorNotice?.message.contains("“Balcony” and the projector") == true)
        #expect(!OutputRoutingManager.shared.isFOHFullscreenActive) // never on the operator's screen instead
    }

    @Test("A recording cut off by a crash still plays")
    func interruptedRecording() async throws {
        let url = temporaryFile("mov"), copy = temporaryFile("mov")
        defer { for u in [url, copy] { try? FileManager.default.removeItem(at: u) } }
        let recorder = try ProgramRecorder(url: url, size: CGSize(width: 320, height: 180), fps: 30, codec: .h264Hardware, bitrateKbps: 500)
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
        let picture = try #require(pixels)
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: picture, formatDescriptionOut: &format)
        for frame in 0..<300 { // ten seconds of video
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                            presentationTimeStamp: CMTime(value: CMTimeValue(frame), timescale: 30), decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?
            CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: picture, formatDescription: try #require(format),
                                                     sampleTiming: &timing, sampleBufferOut: &sample)
            recorder.append(video: MediaSample(buffer: try #require(sample)))
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        // What's on disk right now is what a crash would leave behind. Never stopped, so never finalised.
        var seconds = 0.0
        let deadline = Date().addingTimeInterval(10)
        while seconds < 4, Date() < deadline {
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: url, to: copy)
            seconds = (try? await AVURLAsset(url: copy).load(.duration).seconds) ?? 0
            if seconds < 4 { try await Task.sleep(nanoseconds: 200_000_000) }
        }
        #expect(seconds >= 4, "only \(seconds) s of 10 could be opened")
        let reader = AVAssetImageGenerator(asset: AVURLAsset(url: copy))
        _ = try await reader.image(at: CMTime(value: 3, timescale: 1))
        recorder.finish { _ in }
    }
}
