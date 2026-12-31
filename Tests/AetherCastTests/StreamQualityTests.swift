import CoreMedia
import AVFoundation
import Foundation
import Testing
@testable import AetherCast

@Suite("Stream quality", .serialized)
struct StreamQualityTests {
    struct File: Decodable {
        struct Step: Decodable { var seconds: Int, sent: Double, behind: Double, kbps: Int, health: String }
        struct Case: Decodable { var name: String, max: Int, automatic: Bool, steps: [Step] }
        var cases: [Case]
    }
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test("Decides the same as Windows for every shared case")
    func sharedCases() throws {
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: Self.root.appending(path: "Support/stream-quality-cases.json")))
        #expect(file.cases.count >= 7)
        for c in file.cases {
            var rules = QualityRules(max: c.max, automatic: c.automatic)
            for (i, step) in c.steps.enumerated() {
                for _ in 0..<step.seconds { _ = rules.tick(sentKbps: step.sent, behind: step.behind) }
                #expect(rules.kbps == step.kbps, "\(c.name), step \(i + 1)")
                #expect(rules.health.rawValue == step.health, "\(c.name), step \(i + 1)")
            }
        }
    }

    @Test("Works out how far behind from bytes made and sent")
    func behind() {
        #expect(StreamQuality.behind(made: [100, 200, 300], sent: 300) == 0)
        #expect(StreamQuality.behind(made: [100, 200, 300], sent: 290) == 0.1)
        #expect(StreamQuality.behind(made: [100, 200, 300, 400], sent: 150) == 2.5)
        #expect(StreamQuality.behind(made: [], sent: 0) == 0)
    }

    @Test("A connection lost for being too slow comes back lower; any other keeps its quality")
    func afterADrop() {
        var rules = QualityRules(max: 5000, automatic: true)
        rules.dropped(tooSlow: false)
        #expect(rules.kbps == 5000 && rules.health == .good)
        rules.dropped(tooSlow: true)
        #expect(rules.kbps == 3000 && rules.health == .weak)
    }

    @Test("Suggests a bitrate that leaves room, shared between destinations")
    func suggestion() {
        #expect(UploadTest.suggest(uploadKbps: 50_000, destinations: 1, height: 1080) == 6000)
        #expect(UploadTest.suggest(uploadKbps: 50_000, destinations: 1, height: 720) == 4500)
        #expect(UploadTest.suggest(uploadKbps: 8_000, destinations: 1, height: 1080) == 4500)
        #expect(UploadTest.suggest(uploadKbps: 8_000, destinations: 2, height: 1080) == 2000)
        #expect(UploadTest.suggest(uploadKbps: 2_000, destinations: 1, height: 1080) == nil)
    }

    /// A real stream to a real RTMP server (ffmpeg) over a connection that slows down.
    /// Needs AETHERCAST_FFMPEG=/path/to/ffmpeg; skipped without it.
    @Test("A real stream lowers its quality on a slow connection and never drops",
          .enabled(if: ProcessInfo.processInfo.environment["AETHERCAST_FFMPEG"] != nil))
    @MainActor
    func slowConnection() async throws {
        let ffmpeg = URL(fileURLWithPath: ProcessInfo.processInfo.environment["AETHERCAST_FFMPEG"]!)
        let out = FileManager.default.temporaryDirectory.appending(path: "slow-\(UUID().uuidString).ts")
        defer { try? FileManager.default.removeItem(at: out) }
        let server = Process()
        server.executableURL = ffmpeg
        server.arguments = ["-loglevel", "error", "-y", "-listen", "1", "-i", "rtmp://127.0.0.1:19351/live/k", "-c", "copy", "-f", "mpegts", out.path]
        server.standardInput = FileHandle.nullDevice
        try server.run()
        let link = Process()
        link.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        link.arguments = [Self.root.appending(path: "Support/slow_link.py").path, "19350", "19351", "0:9000,12:1500"]
        try link.run()
        defer { link.terminate(); server.terminate() }
        try await Task.sleep(for: .seconds(1.5))

        let destination = StreamDestination(platform: .customRTMP, serverURL: "rtmp://127.0.0.1:19350/live", streamKey: "k")
        var active: (any StreamTransport)?
        let session = StreamSession(destination: destination, makeTransport: { _ in RTMPTransport() }, attach: { active = $0 }, detach: { _ in active = nil })
        let size = CGSize(width: 1280, height: 720)
        session.start(StreamSettings(size: size, fps: 30, bitrateKbps: 4000))
        defer { session.stop() }

        // A slow pan with camera grain.
        let pictures = (0..<90).map { Self.picture(size, shift: $0 * 3) }
        let started = Date()
        var frame = 0, lowest = 4000, caughtUp = false, log: [String] = []
        while Date().timeIntervalSince(started) < 50 {
            active?.append(video: MediaSample(buffer: Self.sample(pictures[frame % 90])))
            frame += 1
            lowest = min(lowest, session.currentKbps)
            if session.currentKbps < 1500, session.health == .weak { caughtUp = true }
            if frame % 60 == 0 { log.append("\(frame / 30)s \(session.currentKbps) \(session.health.rawValue)") }
            let next = Double(frame) / 30 - Date().timeIntervalSince(started)
            try await Task.sleep(for: .seconds(max(0.001, next)))
        }
        print(log.joined(separator: "\n"))
        #expect(session.state == .live)
        #expect(session.dropCount == 0)
        #expect(lowest < 1500)
        #expect(session.statusText.contains("Quality lowered"))
        #expect(caughtUp, "caught up at the lower quality")
        let written = try FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0
        #expect(written > 2_000_000)
    }

    @Test("A real stream that loses its server comes back by itself",
          .enabled(if: ProcessInfo.processInfo.environment["AETHERCAST_FFMPEG"] != nil))
    @MainActor
    func serverGoesAway() async throws {
        func serve() throws -> Process {
            let server = Process()
            server.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["AETHERCAST_FFMPEG"]!)
            server.arguments = ["-loglevel", "error", "-y", "-listen", "1", "-i", "rtmp://127.0.0.1:19352/live/k", "-c", "copy", "-f", "null", "-"]
            server.standardInput = FileHandle.nullDevice
            try server.run()
            return server
        }
        var server = try serve()
        defer { server.terminate() }
        try await Task.sleep(for: .seconds(1))
        let destination = StreamDestination(platform: .customRTMP, serverURL: "rtmp://127.0.0.1:19352/live", streamKey: "k")
        var active: (any StreamTransport)?
        let session = StreamSession(destination: destination, makeTransport: { _ in RTMPTransport() }, attach: { active = $0 }, detach: { _ in active = nil })
        let size = CGSize(width: 640, height: 360)
        session.start(StreamSettings(size: size, fps: 30, bitrateKbps: 1500))
        defer { session.stop() }
        func run(_ seconds: Double, until done: () -> Bool) async throws {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end, !done() {
                active?.append(video: MediaSample(buffer: Self.sample(Self.picture(size))))
                try await Task.sleep(for: .milliseconds(33))
            }
        }
        try await run(3) { false }
        #expect(session.state == .live)
        kill(server.processIdentifier, SIGKILL)
        try await run(15) { if case .reconnecting = session.state { true } else { false } }
        #expect(session.dropCount == 1, "noticed the loss")
        server = try serve()
        try await run(30) { session.state == .live }
        #expect(session.state == .live)
    }

    private static let grain = (0..<64_000).map { _ in UInt32.random(in: 0...0x1F) * 0x010101 }

    private static func picture(_ size: CGSize, shift: Int = 0) -> CVPixelBuffer {
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
        CVPixelBufferLockBaseAddress(pixels!, [])
        let base = CVPixelBufferGetBaseAddress(pixels!)!, row = CVPixelBufferGetBytesPerRow(pixels!), block = 80
        for y in stride(from: 0, to: Int(size.height), by: block) {
            let line = (base + y * row).assumingMemoryBound(to: UInt32.self)
            for x in 0..<Int(size.width) { // each block its own grey, the same in every frame
                line[x] = UInt32(((x + shift) / block &* 37 &+ y / block &* 91) % 0x60 + 0x40) * 0x010101
            }
            for below in 1..<block where y + below < Int(size.height) { memcpy(base + (y + below) * row, base + y * row, row) }
        }
        // Grain on top, as from a camera in a dark room: the encoder can drop it to save space.
        for y in 0..<Int(size.height) {
            let line = (base + y * row).assumingMemoryBound(to: UInt32.self), from = Int.random(in: 0..<60_000)
            for x in 0..<Int(size.width) { line[x] &+= grain[from + x] }
        }
        CVPixelBufferUnlockBaseAddress(pixels!, [])
        return pixels!
    }

    private static func sample(_ pixels: CVPixelBuffer) -> CMSampleBuffer {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixels, formatDescriptionOut: &format)
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30), presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixels, formatDescription: format!, sampleTiming: &timing, sampleBufferOut: &sample)
        return sample!
    }
}
