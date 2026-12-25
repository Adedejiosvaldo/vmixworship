import Foundation
import AVFoundation
import AudioToolbox

/// Tone and level for one channel: low cut, three-band EQ, compressor and noise gate.
public struct ChannelProcessing: Codable, Hashable, Sendable {
    public var lowCut = false
    /// Below this, sound is cut (rumble, handling noise, air conditioning).
    public var lowCutHz: Double = 100
    public var lowGain: Double = 0     // dB, at 120 Hz
    public var midGain: Double = 0     // dB, at 1 kHz
    public var highGain: Double = 0    // dB, from 8 kHz
    /// Evens out loud and quiet speech.
    public var compressor = false
    /// Quiets the room between phrases.
    public var gate = false

    public init() {}

    public static let off = ChannelProcessing()

    /// A microphone someone speaks into.
    public static let speech: ChannelProcessing = {
        var p = ChannelProcessing()
        p.lowCut = true
        p.lowCutHz = 100
        p.midGain = 2
        p.highGain = 1
        p.compressor = true
        p.gate = true
        return p
    }()

    /// Instruments and singing: only the rumble goes.
    public static let music: ChannelProcessing = {
        var p = ChannelProcessing()
        p.lowCut = true
        p.lowCutHz = 60
        return p
    }()

    public var isOff: Bool { self == .off }

    public var presetName: String {
        switch self {
        case .off: return "Off"
        case .speech: return "Speech"
        case .music: return "Music"
        default: return "Custom"
        }
    }

    // Compressor and gate settings, in dB and seconds.
    static let compressorThreshold: Float = -22
    static let compressorHeadroom: Float = 6
    static let compressorMakeUp: Float = 4
    static let gateThreshold: Float = -50
    static let gateRatio: Float = 4
}

/// The nodes that do the processing for one channel. Inserted between a channel's own mixer
/// and the program mix; bypassed when nothing is switched on.
final class ChannelProcessor: @unchecked Sendable {
    let eq = AVAudioUnitEQ(numberOfBands: 4)
    let dynamics = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))

    init() {
        let bands = eq.bands
        bands[0].filterType = .highPass
        bands[1].filterType = .lowShelf
        bands[1].frequency = 120
        bands[2].filterType = .parametric
        bands[2].frequency = 1000
        bands[2].bandwidth = 1.5
        bands[3].filterType = .highShelf
        bands[3].frequency = 8000
        apply(.off)
    }

    func attach(to engine: AVAudioEngine) {
        engine.attach(eq)
        engine.attach(dynamics)
    }

    func detach(from engine: AVAudioEngine) {
        engine.detach(eq)
        engine.detach(dynamics)
    }

    /// source → EQ → dynamics → destination
    func connect(_ source: AVAudioNode, to destination: AVAudioNode, in engine: AVAudioEngine, format: AVAudioFormat) {
        engine.connect(source, to: eq, format: format)
        engine.connect(eq, to: dynamics, format: format)
        engine.connect(dynamics, to: destination, format: format)
    }

    func apply(_ p: ChannelProcessing) {
        let bands = eq.bands
        bands[0].frequency = Float(p.lowCutHz)
        bands[0].bypass = !p.lowCut
        bands[1].gain = Float(p.lowGain)
        bands[1].bypass = p.lowGain == 0
        bands[2].gain = Float(p.midGain)
        bands[2].bypass = p.midGain == 0
        bands[3].gain = Float(p.highGain)
        bands[3].bypass = p.highGain == 0
        eq.bypass = !p.lowCut && p.lowGain == 0 && p.midGain == 0 && p.highGain == 0

        let unit = dynamics.audioUnit
        func set(_ id: AudioUnitParameterID, _ value: Float) {
            AudioUnitSetParameter(unit, id, kAudioUnitScope_Global, 0, value, 0)
        }
        // The compressor: a gentle ratio above the threshold, with some gain back.
        set(kDynamicsProcessorParam_Threshold, p.compressor ? ChannelProcessing.compressorThreshold : 0)
        set(kDynamicsProcessorParam_HeadRoom, p.compressor ? ChannelProcessing.compressorHeadroom : 40)
        set(kDynamicsProcessorParam_AttackTime, 0.005)
        set(kDynamicsProcessorParam_ReleaseTime, 0.15)
        set(kDynamicsProcessorParam_OverallGain, p.compressor ? ChannelProcessing.compressorMakeUp : 0)
        // The gate: downward expansion below the threshold.
        set(kDynamicsProcessorParam_ExpansionThreshold, p.gate ? ChannelProcessing.gateThreshold : -100)
        set(kDynamicsProcessorParam_ExpansionRatio, p.gate ? ChannelProcessing.gateRatio : 1)
        dynamics.bypass = !p.compressor && !p.gate
    }
}

/// Meters in dBFS: -60 dB at the bottom, 0 dB (full scale) at the top.
public enum MeterScale {
    public static let floor: Float = -60

    public static func decibels(_ linear: Float) -> Float {
        linear <= 0 ? -.infinity : 20 * log10(linear)
    }

    /// 0...1 up the meter.
    public static func position(_ linear: Float) -> Float {
        let db = decibels(linear)
        guard db.isFinite else { return 0 }
        return min(1, max(0, (db - floor) / -floor))
    }
}
