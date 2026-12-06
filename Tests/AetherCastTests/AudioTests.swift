import AVFoundation
import Testing

@testable import AetherCast

/// Feeds a 440 Hz tone in real time, like a microphone would.
private final class ToneFeeder: @unchecked Sendable {
    private let timer: DispatchSourceTimer
    init(_ buffer: LiveAudioBuffer, level: Float = 0.5) {
        timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "tone", qos: .userInteractive))
        let start = DispatchTime.now().uptimeNanoseconds
        nonisolated(unsafe) var sent = 0
        timer.schedule(deadline: .now(), repeating: .milliseconds(10))
        timer.setEventHandler {
            let due = Int(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9 * 48_000)
            let first = sent
            buffer.write(frames: due - first, channels: 1) { _, i in level * sin(Float((first + i) % 48_000) * 2 * .pi * 440 / 48_000) }
            sent = due
        }
        timer.resume()
    }
    func stop() { timer.cancel() }
}

private final class PeakBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Float = 0
    func add(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData else { return }
        lock.lock(); defer { lock.unlock() }
        for i in 0..<Int(buffer.frameLength) { value = max(value, abs(data[0][i])) }
    }
    func take() -> Float { lock.lock(); defer { lock.unlock() }; let v = value; value = 0; return v }
}

/// These tests share the Mac's sound output, so they run one at a time.
@Suite(.serialized) struct AudioTests {
    @Test("Clock drift, either way: no gaps, no growing delay, clean sound",
          arguments: [-300.0, 300])
    func testClockDrift(ppm: Double) {
        let buffer = LiveAudioBuffer()
        let list = AudioBufferList.allocate(maximumBuffers: 2)
        var left = [Float](repeating: 0, count: 512), right = left
        left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                list[0] = AudioBuffer(l); list[1] = AudioBuffer(r)
                var due = 0.0, sent = 0, previous: Float = 0, biggestStep: Float = 0
                var silentBlocks = 0, highest = 0.0, lowest = Double.infinity
                let blocks = 120 * // passes at 600 s too, but that is slow in a debug build
                    48_000 / 512
                for block in 0..<blocks {
                    due += 512 * (1 + ppm / 1_000_000)
                    let count = Int(due) - sent, first = sent
                    buffer.write(frames: count, channels: 1) { _, i in 0.5 * sin(Float((first + i) % 48_000) * 2 * .pi * 440 / 48_000) }
                    sent += count
                    buffer.read(list, frames: 512)
                    guard block > 20 else { previous = l[511]; continue }
                    if l.allSatisfy({ $0 == 0 }) { silentBlocks += 1 }
                    for value in l { biggestStep = max(biggestStep, abs(value - previous)); previous = value }
                    if block > 1000 { highest = max(highest, buffer.fill); lowest = min(lowest, buffer.fill) }
                }
                #expect(silentBlocks == 0)
                #expect(biggestStep < 0.035) // a 440 Hz tone at 0.5 moves at most 0.029 per sample: no clicks
                #expect(lowest > 256)
                #expect(highest < 4096) // never more than 85 ms behind
            }
        }
        free(list.unsafeMutablePointer)
    }

    @Test("A device that stops and comes back refills before playing, and never plays old sound")
    func testGapRecovery() {
        let buffer = LiveAudioBuffer()
        let list = AudioBufferList.allocate(maximumBuffers: 1)
        var out = [Float](repeating: 0, count: 512)
        out.withUnsafeMutableBufferPointer { o in
            list[0] = AudioBuffer(o)
            buffer.read(list, frames: 512)
            #expect(o.allSatisfy { $0 == 0 })
            buffer.write(frames: 4096, channels: 2) { channel, _ in channel == 0 ? 0.25 : 0.5 }
            buffer.read(list, frames: 512)
            #expect(abs(o[100] - 0.25) < 0.001)
            for _ in 0..<20 { buffer.read(list, frames: 512) } // device unplugged
            #expect(o.allSatisfy { $0 == 0 })
            buffer.write(frames: 200, channels: 1) { _, _ in 0.7 }
            buffer.read(list, frames: 512)
            #expect(o.allSatisfy { $0 == 0 }) // not enough yet
            buffer.write(frames: 40_000, channels: 1) { _, _ in 0.7 }
            #expect(buffer.fill <= 2048)
        }
        free(list.unsafeMutablePointer)
    }

    @Test("While on air, the mix never moves to a different microphone by itself")
    func testDeviceChoice() {
        func choose(_ chosen: String?, _ current: String?, _ connected: Set<String>, onAir: Bool, operatorChose: Bool = false) -> String? {
            AudioMixerEngine.chooseDevice(chosen: chosen, current: current, fallback: connected.contains("mac") ? "mac" : nil,
                                          connected: connected, isOnAir: onAir, operatorChose: operatorChose)
        }
        #expect(choose("desk", nil, ["desk", "mac"], onAir: false) == "desk")
        #expect(choose("desk", nil, ["mac"], onAir: false) == "mac")            // off air: use what's there
        #expect(choose("desk", "desk", ["mac"], onAir: true) == nil)            // unplugged on air: silence, not the laptop mic
        #expect(choose("desk", "desk", ["desk", "mac"], onAir: true) == "desk") // plugged back in
        #expect(choose(nil, "usb", ["usb", "mac"], onAir: true) == "usb")       // the Mac's default changed
        #expect(choose(nil, "usb", ["usb", "mac"], onAir: true, operatorChose: true) == "mac")
    }

    private static var hasOutput: Bool {
        let engine = AVAudioEngine()
        return withExtendedLifetime(engine) { engine.outputNode.outputFormat(forBus: 0).sampleRate > 0 }
    }

    @Test("Live sound reaches the program mix, obeys its fader, and survives sources coming and going",
          .enabled(if: hasOutput))
    @MainActor
    func testLiveSoundReachesProgram() async throws {
        let core = AudioCore() // silent on this Mac: monitoring starts off
        let peaks = PeakBox()
        core.onProgramAudio = { peaks.add($0.buffer) }
        core.setMaster(volume: 1, muted: false)
        let source = AudioChannelSource.videoInput(UUID()), other = AudioChannelSource.videoInput(UUID())
        core.setChannel(source, volume: 1, pan: 0)
        let feeder = ToneFeeder(core.attachLive(source))
        defer { feeder.stop() }
        func level() async throws -> Float {
            try await Task.sleep(nanoseconds: 400_000_000)
            _ = peaks.take()
            try await Task.sleep(nanoseconds: 400_000_000)
            return peaks.take()
        }

        #expect(core.engineError == nil)
        #expect(try await level() > 0.2)

        _ = core.attachLive(other)
        #expect(try await level() > 0.2)
        core.detachLive(other)
        #expect(core.isRunning)
        #expect(try await level() > 0.2)

        core.setChannel(source, volume: 0, pan: 0)
        #expect(try await level() < 0.01)
        core.setChannel(source, volume: 1, pan: 0)

        // What macOS sends when headphones or HDMI are plugged in.
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: core.engineForTesting)
        #expect(core.isRunning)
        #expect(try await level() > 0.2)

        // If the engine ever stops, the once-a-second check brings it back.
        core.engineForTesting.stop()
        core.checkHealth()
        #expect(core.isRunning)
        #expect(try await level() > 0.2)
    }

    @Test("A recording really contains the sound", .enabled(if: hasOutput))
    @MainActor
    func testRecordingHasSound() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-sound-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let core = AudioCore()
        core.setMaster(volume: 1, muted: false)
        let source = AudioChannelSource.videoInput(UUID())
        core.setChannel(source, volume: 1, pan: 0)
        let feeder = ToneFeeder(core.attachLive(source))
        defer { feeder.stop() }

        let size = CGSize(width: 320, height: 180)
        let recorder = try ProgramRecorder(url: url, size: size, fps: 30, codec: .h264Hardware, bitrateKbps: 500)
        core.onProgramAudio = { recorder.append(audio: $0) }
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
        let picture = try #require(pixels)
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: picture, formatDescriptionOut: &format)
        for _ in 0..<75 {
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?
            CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: picture, formatDescription: try #require(format),
                                                     sampleTiming: &timing, sampleBufferOut: &sample)
            recorder.append(video: MediaSample(buffer: try #require(sample)))
            try await Task.sleep(nanoseconds: 33_000_000)
        }
        core.onProgramAudio = nil
        let failure: Error? = await withCheckedContinuation { done in recorder.finish { done.resume(returning: $0) } }
        #expect(failure == nil)

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
        ])
        reader.add(output)
        reader.startReading()
        var peak: Float = 0, samples = 0
        while let buffer = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(buffer) {
            var bytes = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / 4)
            let length = bytes.count * 4
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: &bytes)
            samples += bytes.count
            for value in bytes { peak = max(peak, abs(value)) }
        }
        #expect(peak > 0.2)
        #expect(samples > 48_000) // more than half a second, in stereo
    }

    @Test("A video's soundtrack reaches the program mix", .enabled(if: hasOutput))
    @MainActor
    func testVideoSoundReachesProgram() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-tone-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 4))
            buffer.frameLength = buffer.frameCapacity
            for i in 0..<Int(buffer.frameLength) {
                let value = 0.5 * sin(Float(i % 44_100) * 2 * .pi * 440 / 44_100)
                buffer.floatChannelData![0][i] = value
                buffer.floatChannelData![1][i] = value
            }
            try file.write(from: buffer)
        }
        let core = AudioCore()
        let peaks = PeakBox()
        core.onProgramAudio = { peaks.add($0.buffer) }
        core.setMaster(volume: 1, muted: false)
        let id = UUID()
        core.setChannel(.videoInput(id), volume: 1, pan: 0)
        let item = AVPlayerItem(url: url)
        let track = try #require(try await item.asset.loadTracks(withMediaType: .audio).first)
        core.attachTap(inputID: id, item: item, track: track)
        try await Task.sleep(nanoseconds: 200_000_000)
        let player = AVPlayer(playerItem: item) // the tap silences the player itself
        player.play()
        defer { player.pause() }
        var heard: Float = 0
        for _ in 0..<30 where heard < 0.2 {
            try await Task.sleep(nanoseconds: 100_000_000)
            heard = max(heard, peaks.take())
        }
        #expect(heard > 0.2)
    }
}

@Suite struct NDITests {
    @Test("Camera addresses: keeps real IP addresses, drops everything else")
    func testAddresses() {
        #expect(LiveSourceHub.cleanAddresses("10.0.0.5, 10.0.0.6") == "10.0.0.5,10.0.0.6")
        #expect(LiveSourceHub.cleanAddresses("cam1 192.168.1.20;\n10.0.0.300 1.2.3") == "192.168.1.20")
        #expect(LiveSourceHub.cleanAddresses("") == "")
    }

    /// Runs only where NDI's library is installed (or NDI_RUNTIME_DIR_V6 points to it).
    @Test("NDI: a source is found, and its picture and 44.1 kHz sound both arrive",
          .enabled(if: NDIRuntime.shared.isAvailable), .timeLimit(.minutes(1)))
    func testLoopback() async throws {
        let runtime = NDIRuntime.shared
        #expect(runtime.version?.contains(".") == true)
        let name = "Test \(UUID().uuidString.prefix(6))"
        let sender = try #require(runtime.makeSender(name: name))
        defer { runtime.destroySender(sender) }
        let finder = try #require(runtime.makeFinder(extraAddresses: "127.0.0.1"))
        defer { runtime.destroyFinder(finder) }
        var found: String?
        for _ in 0..<100 where found == nil {
            found = runtime.currentSources(finder).first { $0.contains(name) }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let receiver = NDIReceiver(sourceName: try #require(found))
        let sound = LiveAudioBuffer()
        receiver.setAudioTargets([sound])
        receiver.start()
        defer { receiver.stop() }

        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &pixels)
        let picture = try #require(pixels)
        CVPixelBufferLockBaseAddress(picture, [])
        memset(CVPixelBufferGetBaseAddress(picture), 200, CVPixelBufferGetDataSize(picture))
        CVPixelBufferUnlockBaseAddress(picture, [])
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        let tone = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1470))
        tone.frameLength = 1470
        for i in 0..<1470 { for c in 0..<2 { tone.floatChannelData![c][i] = 0.4 * sin(Float(i) * 2 * .pi * 300 / 44_100) } }

        var isDone = false
        for _ in 0..<400 where !isDone {
            runtime.send(video: picture, fps: 30, sender: sender)
            runtime.send(audio: tone, sender: sender)
            try await Task.sleep(nanoseconds: 33_000_000)
            let status = receiver.status
            isDone = status.isConnected && status.width == 320 && status.height == 180 && status.hasAudio && status.fps > 5
        }
        #expect(isDone)
        #expect(receiver.source.currentImage()?.extent.width == 320)
        #expect(sound.deliveryCount > 5)

        let list = AudioBufferList.allocate(maximumBuffers: 1)
        var out = [Float](repeating: 0, count: 1024), peak: Float = 0
        out.withUnsafeMutableBufferPointer { o in
            list[0] = AudioBuffer(o)
            sound.read(list, frames: 1024)
            peak = o.map(abs).max() ?? 0
        }
        free(list.unsafeMutablePointer)
        #expect(peak > 0.3 && peak < 0.5) // same level as was sent
    }
}

private extension AudioBuffer {
    init(_ pointer: UnsafeMutableBufferPointer<Float>) {
        self.init(mNumberChannels: 1, mDataByteSize: UInt32(pointer.count * 4), mData: UnsafeMutableRawPointer(pointer.baseAddress))
    }
}
