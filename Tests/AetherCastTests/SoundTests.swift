import Foundation
import AVFoundation
import Testing
@testable import AetherCast

@Suite("Tone and level", .serialized)
struct SoundProcessingTests {
    /// Plays a sine wave through a channel processor offline and returns the level that comes out.
    func level(frequency: Double, amplitude: Float, through settings: ChannelProcessing, seconds: Double = 1.0) throws -> Float {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        var phase = 0.0
        let step = 2 * Double.pi * frequency / 48_000
        let source = AVAudioSourceNode(format: format) { _, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for frame in 0..<Int(frames) {
                let value = amplitude * Float(sin(phase))
                phase += step
                for buffer in buffers { buffer.mData!.assumingMemoryBound(to: Float.self)[frame] = value }
            }
            return noErr
        }
        let processor = ChannelProcessor()
        engine.attach(source)
        processor.attach(to: engine)
        processor.connect(source, to: engine.mainMixerNode, in: engine, format: format)
        processor.apply(settings)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        try engine.start()
        defer { engine.stop() }
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)!
        var peak: Float = 0
        var rendered = 0
        let total = Int(seconds * 48_000)
        while rendered < total {
            let status = try engine.renderOffline(4096, to: buffer)
            guard status == .success else { break }
            // Measure the second half, after the compressor and gate have settled.
            if rendered > total / 2 {
                let samples = buffer.floatChannelData![0]
                for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[i])) }
            }
            rendered += Int(buffer.frameLength)
        }
        return peak
    }

    @Test("Low cut removes rumble and leaves the voice")
    func lowCut() throws {
        var cut = ChannelProcessing()
        cut.lowCut = true
        cut.lowCutHz = 120
        let rumbleBefore = try level(frequency: 40, amplitude: 0.5, through: .off)
        let rumbleAfter = try level(frequency: 40, amplitude: 0.5, through: cut)
        let voiceAfter = try level(frequency: 1000, amplitude: 0.5, through: cut)
        #expect(rumbleAfter < rumbleBefore * 0.25, "rumble \(rumbleBefore) → \(rumbleAfter)")
        #expect(voiceAfter > 0.4, "voice \(voiceAfter)")
    }

    @Test("Off changes nothing")
    func off() throws {
        let out = try level(frequency: 440, amplitude: 0.5, through: .off)
        #expect(abs(out - 0.5) < 0.02)
    }

    @Test("The gate pushes quiet room noise down; the compressor brings loud speech down")
    func dynamics() throws {
        var gate = ChannelProcessing()
        gate.gate = true
        let quiet: Float = 0.001 // -60 dBFS, below the gate
        #expect(try level(frequency: 1000, amplitude: quiet, through: gate) < quiet * 0.6)

        var compressor = ChannelProcessing()
        compressor.compressor = true
        let loud = try level(frequency: 1000, amplitude: 0.9, through: compressor)
        #expect(loud < 0.85, "loud \(loud)")
    }

    @Test("Presets")
    func presets() {
        #expect(ChannelProcessing.speech.presetName == "Speech" && ChannelProcessing.speech.lowCut && ChannelProcessing.speech.compressor)
        #expect(ChannelProcessing.music.presetName == "Music" && !ChannelProcessing.music.compressor)
        var custom = ChannelProcessing.speech
        custom.highGain = 5
        #expect(custom.presetName == "Custom")
        #expect(ChannelProcessing.off.isOff)
    }

    @Test("Service Check hears only real sound, and holds through pauses")
    func soundHeard() {
        var heard = SoundHeard()
        let now = Date()
        heard.update(0, now: now)
        #expect(!heard.isHeard)
        heard.update(0.001, now: now) // -60 dBFS: room hiss
        #expect(!heard.isHeard)
        heard.update(0.1, now: now)
        #expect(heard.isHeard)
        heard.update(0, now: now.addingTimeInterval(9))
        #expect(heard.isHeard)
        heard.update(0, now: now.addingTimeInterval(11))
        #expect(!heard.isHeard)
    }

    @Test("Meters read in dBFS, and the highest peak holds for a moment")
    func meters() {
        #expect(MeterScale.position(1) == 1)
        #expect(MeterScale.position(0) == 0)
        #expect(abs(MeterScale.position(0.1) - 2.0 / 3.0) < 0.001) // -20 dBFS is two thirds up
        #expect(MeterScale.position(0.0005) == 0)                   // below -60 dB
        var hold = PeakHold()
        let now = Date()
        hold.update(20, now: now)
        hold.update(5, now: now.addingTimeInterval(1))
        #expect(hold.step == 20)
        hold.update(5, now: now.addingTimeInterval(2))
        #expect(hold.step == 5)
    }
}
