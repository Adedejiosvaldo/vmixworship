import SwiftUI

/// Authentic vMix-style Docked Audio Mixer
/// Sits directly to the right of the Video Input Matrix on the main switcher deck.
public struct VMixDockedAudioMixerView: View {
    @ObservedObject public var audio: AudioMixerEngine
    @State private var isCollapsed: Bool = false
    
    public init(audio: AudioMixerEngine) {
        self.audio = audio
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Header Bar
            HStack(spacing: 5) {
                Circle()
                    .fill(BroadcastColors.previewGreen)
                    .frame(width: 6, height: 6)
                
                Text("AUDIO MIXER")
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
                
                Spacer()
                
                // Mute All Panic Button
                Button(action: {
                    for i in audio.channels.indices {
                        audio.channels[i].isMuted = true
                    }
                }) {
                    Image(systemName: "speaker.slash.fill")
                        .font(.system(size: 8))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(3)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                .help("Mute all audio channels")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(BroadcastColors.cardBg)
            
            // Faders Row: Master, Recording, Channels
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    // 1. MASTER STRIP (Green Accent)
                    VMixMasterStrip(audio: audio)
                    
                    Divider().background(BroadcastColors.borderMedium)
                    
                    // 2. INPUT CHANNELS STRIPS
                    ForEach(Array(audio.channels.enumerated()), id: \.element.id) { index, channel in
                        VMixChannelStrip(
                            channel: Binding(
                                get: { audio.channels[index] },
                                set: { audio.channels[index] = $0 }
                            )
                        )
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
        }
        .frame(width: 270)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}

/// Compact Master Output Fader & Peak Meter
private struct VMixMasterStrip: View {
    @ObservedObject var audio: AudioMixerEngine
    
    var body: some View {
        VStack(spacing: 4) {
            // Strip Title
            Text("MASTER")
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(BroadcastColors.previewGreen.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 2))
            
            // Meters + Fader
            HStack(spacing: 3) {
                // Dual LED Peak Meters
                let isMasterClipping = audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98
                VMixLEDMeter(level: audio.masterPeakLeft, isClipping: isMasterClipping)
                VMixLEDMeter(level: audio.masterPeakRight, isClipping: isMasterClipping)
                
                // Vertical Fader
                Slider(value: $audio.masterVolume, in: 0.0...1.25)
                    .accentColor(BroadcastColors.previewGreen)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 80, height: 18)
            }
            .frame(height: 90)
            
            // Gain Readout
            Text("\(Int(audio.masterVolume * 100))%")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(BroadcastColors.textSecondary)
        }
        .frame(width: 52)
        .padding(4)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

/// Compact Channel Strip for Video & Audio Inputs
private struct VMixChannelStrip: View {
    @Binding var channel: AudioChannel
    
    var body: some View {
        VStack(spacing: 4) {
            // Header: Channel Name
            Text(channel.name.uppercased())
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(channel.isMuted ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(channel.isMuted ? BroadcastColors.cardBg : BroadcastColors.cardHover)
                .clipShape(RoundedRectangle(cornerRadius: 2))
            
            // Meters + Fader
            HStack(spacing: 3) {
                // Peak Meter
                VMixLEDMeter(level: channel.peakLevelLeft, isClipping: channel.isClipping)
                
                // Vertical Slider
                Slider(value: $channel.volume, in: 0.0...1.25)
                    .accentColor(channel.isMuted ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 80, height: 18)
            }
            .frame(height: 90)
            
            // Action Buttons: MUTE & SOLO
            HStack(spacing: 2) {
                Button(action: {
                    channel.isMuted.toggle()
                }) {
                    Text("M")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 14)
                        .background(channel.isMuted ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                .help("Mute Channel")
                
                Button(action: {
                    channel.isSolo.toggle()
                }) {
                    Text("S")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 14)
                        .background(channel.isSolo ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                        .foregroundColor(channel.isSolo ? .black : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                .help("Solo Channel")
            }
        }
        .frame(width: 48)
        .padding(4)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

/// Broadcast 16-Segment LED Ladder Peak Meter
private struct VMixLEDMeter: View {
    var level: Float
    var isClipping: Bool
    
    private let segments = 14
    
    var body: some View {
        VStack(spacing: 1) {
            ForEach(0..<segments, id: \.self) { i in
                let segIndex = segments - 1 - i
                let threshold = Float(segIndex) / Float(segments)
                let isLit = level >= threshold
                
                Rectangle()
                    .fill(segmentColor(for: segIndex, isLit: isLit))
                    .frame(width: 4, height: 5)
            }
        }
        .padding(1)
        .background(Color.black.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 1))
    }
    
    private func segmentColor(for index: Int, isLit: Bool) -> Color {
        guard isLit else {
            return Color.white.opacity(0.06)
        }
        if index >= 12 {
            return BroadcastColors.vuRed
        } else if index >= 9 {
            return BroadcastColors.vuYellow
        } else {
            return BroadcastColors.vuGreen
        }
    }
}
