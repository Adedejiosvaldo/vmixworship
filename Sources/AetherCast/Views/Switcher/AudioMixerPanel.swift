import SwiftUI

public enum AudioMixerWidthMode: String, CaseIterable, Identifiable {
    case compact = "Compact"
    case standard = "Standard"
    case expanded = "Expanded"
    
    public var id: String { rawValue }
    
    public var width: CGFloat {
        switch self {
        case .compact: return 48
        case .standard: return 295
        case .expanded: return 520
        }
    }
}

/// Audio mixer docked beside the inputs on the Switcher
/// Sits directly to the right of the Video Input Matrix on the main switcher deck.
public struct AudioMixerPanel: View {
    @ObservedObject public var audio: AudioMixerEngine
    @AppStorage("audioMixerMode") private var widthModeRaw: String = AudioMixerWidthMode.standard.rawValue
    
    private var mode: AudioMixerWidthMode {
        AudioMixerWidthMode(rawValue: widthModeRaw) ?? .standard
    }
    
    public init(audio: AudioMixerEngine) {
        self.audio = audio
    }
    
    public var body: some View {
        Group {
            if mode == .compact {
                compactMasterTower
            } else {
                fullMixerConsole
            }
        }
        .frame(width: mode.width)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: mode)
    }
    
    // MARK: - Compact Mode (48px Vertical Master Tower)
    private var compactMasterTower: some View {
        VStack(spacing: 6) {
            // Uncollapse / Expand button
            Button(action: {
                withAnimation { widthModeRaw = AudioMixerWidthMode.standard.rawValue }
            }) {
                Image(systemName: "chevron.left.2")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .frame(width: 38, height: 24)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            .buttonStyle(.broadcastPress(scale: 0.95))
            .help("Expand Audio Mixer")
            
            Text("MASTER")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(BroadcastColors.previewGreen.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Dual LED Peak Meters
            HStack(spacing: 3) {
                let isMasterClipping = audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98
                LEDMeter(level: audio.masterPeakLeft, isClipping: isMasterClipping)
                LEDMeter(level: audio.masterPeakRight, isClipping: isMasterClipping)
            }
            .frame(maxHeight: .infinity)
            
            // Gain %
            Text("\(Int(audio.masterVolume * 100))%")
                .monospacedDigit()
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(BroadcastColors.textSecondary)
            
            // Master Mute
            Button(action: {
                let allMuted = audio.channels.allSatisfy { $0.isMuted }
                for i in audio.channels.indices {
                    audio.channels[i].isMuted = !allMuted
                }
            }) {
                Image(systemName: "speaker.slash.fill")
                    .font(.system(size: 9.5))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(width: 36, height: 22)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            .buttonStyle(.broadcastPress(scale: 0.95))
            .help("Mute all audio channels")
        }
        .padding(4)
    }
    
    // MARK: - Full Console (Standard or Expanded)
    private var fullMixerConsole: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Header Bar
            HStack(spacing: 5) {
                Circle()
                    .fill(BroadcastColors.previewGreen)
                    .frame(width: 5.5, height: 5.5)
                
                Text("AUDIO MIXER")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
                
                Spacer()
                
                // Width Mode Switcher: Compact | Standard | Wide
                HStack(spacing: 1.5) {
                    Button(action: {
                        withAnimation { widthModeRaw = AudioMixerWidthMode.compact.rawValue }
                    }) {
                        Image(systemName: "sidebar.right")
                            .font(.system(size: 9))
                            .frame(width: 18, height: 18)
                            .background(Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.broadcastPress(scale: 0.94))
                    .help("Collapse to compact meter tower")
                    
                    Button(action: {
                        withAnimation {
                            widthModeRaw = mode == .expanded ? AudioMixerWidthMode.standard.rawValue : AudioMixerWidthMode.expanded.rawValue
                        }
                    }) {
                        Image(systemName: mode == .expanded ? "arrow.right.and.line.vertical.and.arrow.left" : "arrow.left.and.line.vertical.and.arrow.right")
                            .font(.system(size: 9))
                            .foregroundColor(mode == .expanded ? BroadcastColors.accent : BroadcastColors.textSecondary)
                            .frame(width: 18, height: 18)
                            .background(mode == .expanded ? BroadcastColors.accent.opacity(0.2) : Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.broadcastPress(scale: 0.94))
                    .help(mode == .expanded ? "Switch to Standard Width (275px)" : "Expand Mixer Console (500px)")
                }
                .foregroundColor(BroadcastColors.textMuted)
                
                // Mute All Panic Button
                Button(action: {
                    for i in audio.channels.indices {
                        audio.channels[i].isMuted = true
                    }
                }) {
                    Image(systemName: "speaker.slash.fill")
                        .font(.system(size: 10))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(3.5)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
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
                    MasterStrip(audio: audio)
                    
                    Divider().background(BroadcastColors.borderMedium)
                    
                    // 2. INPUT CHANNELS STRIPS
                    ForEach(Array(audio.channels.enumerated()), id: \.element.id) { index, channel in
                        ChannelStrip(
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
    }
}

/// Compact Master Output Fader & Peak Meter
private struct MasterStrip: View {
    @ObservedObject var audio: AudioMixerEngine
    
    var body: some View {
        VStack(spacing: 4) {
            // Strip Title
            Text("MASTER")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(BroadcastColors.previewGreen.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Meters + Fader
            HStack(spacing: 3) {
                // Dual LED Peak Meters
                let isMasterClipping = audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98
                LEDMeter(level: audio.masterPeakLeft, isClipping: isMasterClipping)
                LEDMeter(level: audio.masterPeakRight, isClipping: isMasterClipping)
                
                // Vertical Fader
                Slider(value: $audio.masterVolume, in: 0.0...1.25)
                    .accentColor(BroadcastColors.textPrimary)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 80, height: 18)
            }
            .frame(height: 90)
            
            // Gain Readout
            Text("\(Int(audio.masterVolume * 100))%")
                .monospacedDigit()
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(BroadcastColors.textSecondary)
        }
        .frame(width: 52)
        .padding(4)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// Compact Channel Strip for Video & Audio Inputs
private struct ChannelStrip: View {
    @Binding var channel: AudioChannel
    
    var body: some View {
        VStack(spacing: 4) {
            // Header: Channel Name + AFV Tag
            HStack(spacing: 2) {
                Text(channel.name)
                    .font(.system(size: 10, weight: .medium))
                    .help(channel.name)
                    .foregroundColor(channel.isMuted ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                    .lineLimit(1)
                
                if channel.audioFollowVideo {
                    Text("AFV")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(BroadcastColors.accent)
                        .padding(.horizontal, 2)
                        .padding(.vertical, 1)
                        .background(BroadcastColors.accent.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .background(channel.isMuted ? BroadcastColors.cardBg : BroadcastColors.cardHover)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Meters + Fader
            HStack(spacing: 3) {
                // Peak Meter
                LEDMeter(level: channel.peakLevelLeft, isClipping: channel.isClipping)
                
                // Vertical Slider
                Slider(value: $channel.volume, in: 0.0...1.25)
                    .accentColor(channel.isMuted ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 80, height: 18)
            }
            .frame(height: 90)
            
            // Gain Readout
            Text("\(Int(channel.volume * 100))%")
                .monospacedDigit()
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(BroadcastColors.textMuted)
            
            // Action Buttons: MUTE & SOLO
            HStack(spacing: 2) {
                Button(action: {
                    channel.isMuted.toggle()
                }) {
                    Text("M")
                        .font(.system(size: 10, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .background(channel.isMuted ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.broadcastPress(scale: 0.94))
                .help("Mute Channel")
                
                Button(action: {
                    channel.isSolo.toggle()
                }) {
                    Text("S")
                        .font(.system(size: 10, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .background(channel.isSolo ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                        .foregroundColor(channel.isSolo ? .black : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.broadcastPress(scale: 0.94))
                .help("Solo Channel")
            }
        }
        .frame(width: 68)
        .padding(4)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// Broadcast 16-Segment LED Ladder Peak Meter
private struct LEDMeter: View {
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
