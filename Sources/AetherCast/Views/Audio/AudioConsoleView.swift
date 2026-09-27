import SwiftUI

public struct AudioConsoleView: View {
    @ObservedObject public var audio: AudioMixerEngine
    
    public init(audio: AudioMixerEngine) {
        self.audio = audio
    }
    
    public var body: some View {
        HStack(spacing: 12) {
            // Channel Strips ScrollView
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(audio.channels.enumerated()), id: \.element.id) { index, channel in
                        AudioChannelStripView(
                            channel: Binding(
                                get: { audio.channels[index] },
                                set: { audio.channels[index] = $0 }
                            )
                        )
                    }
                }
                .padding(.vertical, 4)
            }
            
            Divider().background(BroadcastColors.borderSubtle)
            
            // MASTER OUTPUT STRIP
            MasterChannelStripView(audio: audio)
        }
        .padding(10)
        .studioCard()
    }
}

public struct AudioChannelStripView: View {
    @Binding public var channel: AudioChannel
    
    public var body: some View {
        VStack(spacing: 8) {
            // Header: Name & Input Source
            VStack(spacing: 1) {
                Text(channel.name.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                Text(channel.sourceName)
                    .font(.system(size: 8))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .frame(height: 24)
            
            // 3-Band Quick EQ
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Text("HI").font(.system(size: 7, weight: .bold)).foregroundColor(BroadcastColors.textMuted)
                    Slider(value: $channel.eqHighGain, in: -12...12)
                        .accentColor(BroadcastColors.borderBright)
                }
                HStack(spacing: 4) {
                    Text("MID").font(.system(size: 7, weight: .bold)).foregroundColor(BroadcastColors.textMuted)
                    Slider(value: $channel.eqMidGain, in: -12...12)
                        .accentColor(BroadcastColors.borderBright)
                }
                HStack(spacing: 4) {
                    Text("LOW").font(.system(size: 7, weight: .bold)).foregroundColor(BroadcastColors.textMuted)
                    Slider(value: $channel.eqLowGain, in: -12...12)
                        .accentColor(BroadcastColors.borderBright)
                }
            }
            .frame(width: 80)
            .padding(4)
            .background(Color.black.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Pan slider
            VStack(spacing: 1) {
                Text("PAN")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Slider(value: $channel.pan, in: -1.0...1.0)
                    .accentColor(BroadcastColors.borderBright)
                    .frame(width: 70)
            }
            
            // Meter + Fader Area
            HStack(spacing: 6) {
                // Stereo VU Meter
                StereoVUMeter(
                    leftLevel: channel.peakLevelLeft,
                    rightLevel: channel.peakLevelRight,
                    isClipping: channel.isClipping,
                    height: 110
                )
                
                // Vertical Fader
                VStack(spacing: 0) {
                    Slider(value: $channel.volume, in: 0.0...1.25)
                        .accentColor(BroadcastColors.textPrimary)
                        .frame(width: 110)
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 20, height: 110)
            }
            .padding(.vertical, 2)
            
            // dB Readout
            Text(channel.volumeDbString)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 66, height: 16)
                .background(Color.black.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 2))
            
            // Buttons: AFV / SOLO / MUTE
            VStack(spacing: 3) {
                // AFV
                Button(action: {
                    channel.audioFollowVideo.toggle()
                }) {
                    Text("AFV")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 16)
                        .background(channel.audioFollowVideo ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                        .foregroundColor(channel.audioFollowVideo ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                
                HStack(spacing: 3) {
                    // SOLO
                    Button(action: {
                        channel.isSolo.toggle()
                    }) {
                        Text("SOLO")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 18)
                            .background(channel.isSolo ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                            .foregroundColor(channel.isSolo ? .black : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                    
                    // MUTE
                    Button(action: {
                        channel.isMuted.toggle()
                    }) {
                        Text("MUTE")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 18)
                            .background(channel.isMuted ? BroadcastColors.programRed : BroadcastColors.cardBg)
                            .foregroundColor(channel.isMuted ? .white : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: 86)
        }
        .padding(8)
        .frame(width: 102)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}

public struct MasterChannelStripView: View {
    @ObservedObject public var audio: AudioMixerEngine
    
    public var body: some View {
        VStack(spacing: 8) {
            // Header
            VStack(spacing: 1) {
                Text("MASTER")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.programRed)
                Text("PGM OUT")
                    .font(.system(size: 8))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .frame(height: 24)
            
            // Limiter Indicator Light
            HStack(spacing: 4) {
                Circle()
                    .fill(audio.isLimiterEngaged ? BroadcastColors.programRed : Color.white.opacity(0.15))
                    .frame(width: 5, height: 5)
                Text("LIMITER")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(audio.isLimiterEngaged ? .white : BroadcastColors.textMuted)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.black.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 2))
            
            Spacer()
            
            // Stereo Meter + Master Fader
            HStack(spacing: 6) {
                StereoVUMeter(
                    leftLevel: audio.masterPeakLeft,
                    rightLevel: audio.masterPeakRight,
                    isClipping: audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98,
                    height: 125
                )
                
                VStack(spacing: 0) {
                    Slider(value: $audio.masterVolume, in: 0.0...1.25)
                        .accentColor(BroadcastColors.programRed)
                        .frame(width: 125)
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 20, height: 125)
            }
            
            // Master dB Readout
            let db = audio.isMasterMuted ? "-∞ dB" : String(format: "%+.1f dB", 20.0 * log10(max(0.001, audio.masterVolume)))
            Text(db)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(BroadcastColors.programRed)
                .frame(width: 66, height: 18)
                .background(Color.black.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 2))
            
            // Master MUTE
            Button(action: {
                audio.isMasterMuted.toggle()
            }) {
                Text(audio.isMasterMuted ? "UNMUTE" : "MASTER MUTE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .frame(width: 86, height: 22)
                    .background(audio.isMasterMuted ? BroadcastColors.programRed : BroadcastColors.cardBg)
                    .foregroundColor(audio.isMasterMuted ? .white : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(audio.isMasterMuted ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .frame(width: 105)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
        )
    }
}
