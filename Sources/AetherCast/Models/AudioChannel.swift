import Foundation
import SwiftUI

/// Where a mixer channel's audio comes from.
public enum AudioChannelSource: Hashable, Sendable {
    /// The selected audio interface / microphone (CoreAudio device UID).
    case device(String)
    /// The soundtrack of a video-file input.
    case videoInput(UUID)
}

public struct AudioChannel: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var source: AudioChannelSource
    public var name: String
    public var sourceName: String
    public var volume: Double // 0.0 (silent) to 1.0 (0dB) to 1.25 (+2dB boost)
    public var pan: Double // -1.0 (Left) to +1.0 (Right)
    public var isMuted: Bool
    public var isSolo: Bool
    public var audioFollowVideo: Bool
    public var peakLevelLeft: Float // 0.0 to 1.0
    public var peakLevelRight: Float // 0.0 to 1.0
    public var isClipping: Bool
    public var eqLowGain: Double // -12 to +12 dB
    public var eqMidGain: Double // -12 to +12 dB
    public var eqHighGain: Double // -12 to +12 dB
    
    public init(
        id: UUID = UUID(),
        source: AudioChannelSource,
        name: String,
        sourceName: String,
        volume: Double = 0.85,
        pan: Double = 0.0,
        isMuted: Bool = false,
        isSolo: Bool = false,
        audioFollowVideo: Bool = false,
        peakLevelLeft: Float = 0.0,
        peakLevelRight: Float = 0.0,
        isClipping: Bool = false,
        eqLowGain: Double = 0.0,
        eqMidGain: Double = 0.0,
        eqHighGain: Double = 0.0
    ) {
        self.id = id
        self.source = source
        self.name = name
        self.sourceName = sourceName
        self.volume = volume
        self.pan = pan
        self.isMuted = isMuted
        self.isSolo = isSolo
        self.audioFollowVideo = audioFollowVideo
        self.peakLevelLeft = peakLevelLeft
        self.peakLevelRight = peakLevelRight
        self.isClipping = isClipping
        self.eqLowGain = eqLowGain
        self.eqMidGain = eqMidGain
        self.eqHighGain = eqHighGain
    }
    
    public var volumeDbString: String {
        if isMuted || volume <= 0.001 { return "-∞ dB" }
        let db = 20.0 * log10(volume)
        return String(format: "%+.1f dB", db)
    }
}
