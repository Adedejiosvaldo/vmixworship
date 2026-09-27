import Foundation
import SwiftUI
import Combine

@MainActor
public final class AudioMixerEngine: ObservableObject {
    public static let shared = AudioMixerEngine()
    
    @Published public var channels: [AudioChannel] = []
    @Published public var masterVolume: Double = 0.90 // 0dB reference
    @Published public var masterPeakLeft: Float = 0.0
    @Published public var masterPeakRight: Float = 0.0
    @Published public var isMasterMuted: Bool = false
    @Published public var isLimiterEngaged: Bool = false
    
    private var meterTask: Task<Void, Never>?
    
    public init() {
        setupDefaultChannels()
        startAudioMetering()
    }
    
    private func setupDefaultChannels() {
        self.channels = [
            AudioChannel(
                name: "Cam 1 (Pulpit)",
                sourceName: "Input 1",
                volume: 0.85,
                pan: 0.0,
                isMuted: false,
                isSolo: false,
                audioFollowVideo: false
            ),
            AudioChannel(
                name: "Cam 2 (Worship)",
                sourceName: "Input 2",
                volume: 0.80,
                pan: -0.1,
                isMuted: false,
                isSolo: false,
                audioFollowVideo: true
            ),
            AudioChannel(
                name: "Worship Media / Pads",
                sourceName: "Input 4",
                volume: 0.70,
                pan: 0.0,
                isMuted: false,
                isSolo: false,
                audioFollowVideo: false
            ),
            AudioChannel(
                name: "Pastor Wireless Mic",
                sourceName: "Line In 1",
                volume: 0.92,
                pan: 0.0,
                isMuted: false,
                isSolo: false,
                audioFollowVideo: false
            ),
            AudioChannel(
                name: "Choir / Ambient",
                sourceName: "Line In 2",
                volume: 0.65,
                pan: 0.2,
                isMuted: false,
                isSolo: false,
                audioFollowVideo: false
            )
        ]
    }
    
    public func startAudioMetering() {
        meterTask?.cancel()
        meterTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 40_000_000) // 25 fps metering
                guard let self = self else { break }
                self.updateMeterLevels()
            }
        }
    }
    
    private func updateMeterLevels() {
        let t = Date().timeIntervalSinceReferenceDate
        var sumLeft: Float = 0.0
        var sumRight: Float = 0.0
        
        let hasSolo = channels.contains { $0.isSolo }
        
        for i in 0..<channels.count {
            var ch = channels[i]
            
            let isAudible = !ch.isMuted && (!hasSolo || ch.isSolo)
            if isAudible {
                let baseWave = Float(sin(t * 3.5 + Double(i) * 1.7) * 0.5 + 0.5)
                let noise = Float.random(in: -0.08...0.08)
                let rawLevel = max(0.0, min(1.0, (baseWave * 0.75 + 0.2 + noise))) * Float(ch.volume)
                
                let panVal = Float(ch.pan)
                let leftGain = sqrt(0.5 * (1.0 - panVal))
                let rightGain = sqrt(0.5 * (1.0 + panVal))
                
                ch.peakLevelLeft = rawLevel * leftGain
                ch.peakLevelRight = rawLevel * rightGain
                ch.isClipping = rawLevel > 0.98
                
                sumLeft += ch.peakLevelLeft
                sumRight += ch.peakLevelRight
            } else {
                ch.peakLevelLeft = 0.0
                ch.peakLevelRight = 0.0
                ch.isClipping = false
            }
            
            channels[i] = ch
        }
        
        if isMasterMuted {
            self.masterPeakLeft = 0.0
            self.masterPeakRight = 0.0
            self.isLimiterEngaged = false
        } else {
            let masterVolF = Float(masterVolume)
            let mLeft = (sumLeft / Float(max(1, channels.count))) * 1.8 * masterVolF
            let mRight = (sumRight / Float(max(1, channels.count))) * 1.8 * masterVolF
            
            self.masterPeakLeft = min(1.0, mLeft)
            self.masterPeakRight = min(1.0, mRight)
            self.isLimiterEngaged = mLeft > 0.95 || mRight > 0.95
        }
    }
    
    public func handleAudioFollowVideo(activeProgramInputIndex: Int) {
        for i in 0..<channels.count {
            if channels[i].audioFollowVideo {
                let channelMatchesInput = (i + 1) == activeProgramInputIndex
                channels[i].isMuted = !channelMatchesInput
            }
        }
    }
}
