import SwiftUI

public enum AudioMixerWidthMode: String, CaseIterable, Identifiable {
    case compact = "Compact"
    case standard = "Standard"
    case expanded = "Expanded"

    public var id: String { rawValue }

    public var width: CGFloat {
        switch self {
        case .compact: return 54
        case .standard: return 296
        case .expanded: return 520
        }
    }
}

/// Audio mixer docked beside the inputs on the Switcher.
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
        .background(BroadcastColors.canvasBg)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: mode)
    }

    // MARK: - Compact Mode
    private var compactMasterTower: some View {
        VStack(spacing: 8) {
            Button(action: {
                withAnimation { widthModeRaw = AudioMixerWidthMode.standard.rawValue }
            }) {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .frame(width: 38, height: 24)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(.broadcastPress)
            .help("Expand Audio Mixer")

            Text("Main")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(BroadcastColors.textSecondary)

            HStack(spacing: 3) {
                let isMasterClipping = audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98
                LEDMeter(level: audio.masterPeakLeft, isClipping: isMasterClipping)
                LEDMeter(level: audio.masterPeakRight, isClipping: isMasterClipping)
            }
            .frame(maxHeight: .infinity)

            Text("\(Int(audio.masterVolume * 100))%")
                .monospacedDigit()
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(BroadcastColors.textMuted)

            Button(action: {
                audio.toggleMuteAll()
            }) {
                Image(systemName: "speaker.slash")
                    .font(.system(size: 11))
                    .foregroundColor(BroadcastColors.textMuted)
                    .frame(width: 38, height: 24)
                    .background(BroadcastColors.surfaceBg)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(.broadcastPress)
            .help("Mute all channels (click again to unmute all)")
        }
        .padding(6)
    }

    // MARK: - Full Console
    private var fullMixerConsole: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Pane Header Bar (matches Inputs 36pt header)
            HStack(spacing: 6) {
                Text("Audio Mixer")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textSecondary)

                Spacer()

                HStack(spacing: 3) {
                    Button(action: {
                        withAnimation { widthModeRaw = AudioMixerWidthMode.compact.rawValue }
                    }) {
                        Image(systemName: "sidebar.right")
                            .font(.system(size: 11))
                            .frame(width: 22, height: 22)
                            .background(BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.broadcastPress)
                    .help("Collapse to compact meter tower")

                    Button(action: {
                        withAnimation {
                            widthModeRaw = mode == .expanded ? AudioMixerWidthMode.standard.rawValue : AudioMixerWidthMode.expanded.rawValue
                        }
                    }) {
                        Image(systemName: mode == .expanded ? "arrow.right.and.line.vertical.and.arrow.left" : "arrow.left.and.line.vertical.and.arrow.right")
                            .font(.system(size: 10))
                            .foregroundColor(mode == .expanded ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                            .frame(width: 22, height: 22)
                            .background(mode == .expanded ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.broadcastPress)
                    .help(mode == .expanded ? "Standard Width" : "Expand Mixer Console")
                }
                .foregroundColor(BroadcastColors.textMuted)

                Button(action: {
                    audio.toggleMuteAll()
                }) {
                    Image(systemName: "speaker.slash")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(width: 22, height: 22)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help("Mute all channels (click again to unmute all)")
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)

            // Faders Row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    MasterStrip(audio: audio)

                    Rectangle()
                        .fill(BroadcastColors.borderSubtle)
                        .frame(width: 1, height: 148)
                        .padding(.vertical, 4)

                    ForEach(Array(audio.channels.enumerated()), id: \.element.id) { index, channel in
                        ChannelStrip(
                            channel: Binding(
                                get: { audio.channels[index] },
                                set: { audio.channels[index] = $0 }
                            )
                        )
                    }
                }
                .padding(12)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Master Output Fader & Peak Meter
private struct MasterStrip: View {
    @ObservedObject var audio: AudioMixerEngine

    var body: some View {
        VStack(spacing: 6) {
            Text("Main")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(BroadcastColors.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 4))

            HStack(spacing: 4) {
                let isMasterClipping = audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98
                LEDMeter(level: audio.masterPeakLeft, isClipping: isMasterClipping)
                LEDMeter(level: audio.masterPeakRight, isClipping: isMasterClipping)

                Slider(value: $audio.masterVolume, in: 0.0...1.25)
                    .accentColor(BroadcastColors.textPrimary)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 80, height: 18)
            }
            .frame(height: 92)

            Text("\(Int(audio.masterVolume * 100))%")
                .monospacedDigit()
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(BroadcastColors.textSecondary)
        }
        .frame(width: 58)
        .padding(6)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}

/// Channel Strip for Video & Audio Inputs
private struct ChannelStrip: View {
    @Binding var channel: AudioChannel

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 3) {
                Text(channel.name)
                    .font(.system(size: 11, weight: .medium))
                    .help(channel.name)
                    .foregroundColor(channel.isMuted ? BroadcastColors.textMuted : BroadcastColors.textSecondary)
                    .lineLimit(1)

                if channel.audioFollowVideo {
                    Text("AFV")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
            .background(BroadcastColors.surfaceBg)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            HStack(spacing: 4) {
                LEDMeter(level: channel.peakLevelLeft, isClipping: channel.isClipping)

                Slider(value: $channel.volume, in: 0.0...1.25)
                    .accentColor(channel.isMuted ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 80, height: 18)
            }
            .frame(height: 92)

            Text("\(Int(channel.volume * 100))%")
                .monospacedDigit()
                .font(.system(size: 11))
                .foregroundColor(BroadcastColors.textMuted)

            HStack(spacing: 3) {
                Button(action: {
                    channel.isMuted.toggle()
                }) {
                    Text("M")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(channel.isMuted ? BroadcastColors.programRed.opacity(0.85) : BroadcastColors.surfaceBg)
                        .foregroundColor(channel.isMuted ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5))
                }
                .buttonStyle(.broadcastPress)
                .help("Mute Channel")

                Button(action: {
                    channel.isSolo.toggle()
                }) {
                    Text("S")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(channel.isSolo ? BroadcastColors.cardHover : BroadcastColors.surfaceBg)
                        .foregroundColor(channel.isSolo ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3.5)
                                .stroke(channel.isSolo ? BroadcastColors.borderBright : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.broadcastPress)
                .help("Solo Channel")
            }
        }
        .frame(width: 70)
        .padding(6)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}

/// 14-Segment LED Peak Meter
private struct LEDMeter: View {
    var level: Float
    var isClipping: Bool

    private let segments = 14

    var body: some View {
        VStack(spacing: 1.5) {
            ForEach(0..<segments, id: \.self) { i in
                let segIndex = segments - 1 - i
                let threshold = Float(segIndex) / Float(segments)
                let isLit = level >= threshold

                Rectangle()
                    .fill(segmentColor(for: segIndex, isLit: isLit))
                    .frame(width: 3.5, height: 4.5)
            }
        }
        .padding(1.5)
        .background(BroadcastColors.canvasBg)
        .clipShape(RoundedRectangle(cornerRadius: 2))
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
