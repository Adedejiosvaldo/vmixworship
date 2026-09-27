import SwiftUI

public struct AudioConsoleView: View {
    @ObservedObject public var audio: AudioMixerEngine
    
    public init(audio: AudioMixerEngine) {
        self.audio = audio
    }
    
    public var body: some View {
        HStack(spacing: 14) {
            // Channel Strips ScrollView
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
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
        .padding(14)
        .studioCard()
    }
}

public struct AudioChannelStripView: View {
    @Binding public var channel: AudioChannel
    
    public var body: some View {
        VStack(spacing: 10) {
            // Header: Name & Input Source
            VStack(spacing: 2) {
                Text(channel.name.uppercased())
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(channel.sourceName)
                    .font(.system(size: 8))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .frame(height: 28)
            
            // 3-Band Quick EQ
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Text("HI").font(.system(size: 8, weight: .bold)).foregroundColor(BroadcastColors.textMuted)
                    Slider(value: $channel.eqHighGain, in: -12...12)
                        .accentColor(BroadcastColors.cueCyan)
                }
                HStack(spacing: 4) {
                    Text("MID").font(.system(size: 8, weight: .bold)).foregroundColor(BroadcastColors.textMuted)
                    Slider(value: $channel.eqMidGain, in: -12...12)
                        .accentColor(BroadcastColors.cueCyan)
                }
                HStack(spacing: 4) {
                    Text("LOW").font(.system(size: 8, weight: .bold)).foregroundColor(BroadcastColors.textMuted)
                    Slider(value: $channel.eqLowGain, in: -12...12)
                        .accentColor(BroadcastColors.cueCyan)
                }
            }
            .frame(width: 85)
            .padding(6)
            .background(Color.black.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            
            // Pan slider
            VStack(spacing: 1) {
                Text("PAN")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                Slider(value: $channel.pan, in: -1.0...1.0)
                    .accentColor(BroadcastColors.worshipPurple)
                    .frame(width: 75)
            }
            
            // Meter + Fader Area
            HStack(spacing: 8) {
                // Stereo VU Meter
                StereoVUMeter(
                    leftLevel: channel.peakLevelLeft,
                    rightLevel: channel.peakLevelRight,
                    isClipping: channel.isClipping,
                    height: 120
                )
                
                // Vertical Fader
                VStack(spacing: 0) {
                    Slider(value: $channel.volume, in: 0.0...1.25)
                        .accentColor(BroadcastColors.previewGreen)
                        .frame(width: 120)
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 24, height: 120)
            }
            .padding(.vertical, 4)
            
            // dB Readout
            Text(channel.volumeDbString)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 70, height: 18)
                .background(Color.black.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Buttons: AFV / SOLO / MUTE
            VStack(spacing: 4) {
                // AFV (Audio Follow Video)
                Button(action: {
                    channel.audioFollowVideo.toggle()
                }) {
                    Text("AFV")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .background(channel.audioFollowVideo ? BroadcastColors.cueCyan : BroadcastColors.cardBg)
                        .foregroundColor(channel.audioFollowVideo ? .black : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                .buttonStyle(.plain)
                
                HStack(spacing: 4) {
                    // SOLO
                    Button(action: {
                        channel.isSolo.toggle()
                    }) {
                        Text("SOLO")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 20)
                            .background(channel.isSolo ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                            .foregroundColor(channel.isSolo ? .black : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.plain)
                    
                    // MUTE
                    Button(action: {
                        channel.isMuted.toggle()
                    }) {
                        Text("MUTE")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 20)
                            .background(channel.isMuted ? BroadcastColors.programRed : BroadcastColors.cardBg)
                            .foregroundColor(channel.isMuted ? .white : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: 90)
        }
        .padding(10)
        .frame(width: 110)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}

public struct MasterChannelStripView: View {
    @ObservedObject public var audio: AudioMixerEngine
    
    public var body: some View {
        VStack(spacing: 10) {
            // Header
            VStack(spacing: 2) {
                Text("MASTER")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.programRed)
                Text("PGM OUT")
                    .font(.system(size: 8))
                    .foregroundColor(BroadcastColors.textMuted)
            }
            .frame(height: 28)
            
            // Limiter Indicator Light
            HStack(spacing: 4) {
                Circle()
                    .fill(audio.isLimiterEngaged ? BroadcastColors.programRed : Color.white.opacity(0.15))
                    .frame(width: 6, height: 6)
                    .shadow(color: audio.isLimiterEngaged ? BroadcastColors.programRed : .clear, radius: 4)
                Text("LIMITER")
                    .font(.system(size: 7, weight: .black))
                    .foregroundColor(audio.isLimiterEngaged ? .white : BroadcastColors.textMuted)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            
            Spacer()
            
            // Stereo Meter + Master Fader
            HStack(spacing: 8) {
                StereoVUMeter(
                    leftLevel: audio.masterPeakLeft,
                    rightLevel: audio.masterPeakRight,
                    isClipping: audio.masterPeakLeft > 0.98 || audio.masterPeakRight > 0.98,
                    height: 140
                )
                
                VStack(spacing: 0) {
                    Slider(value: $audio.masterVolume, in: 0.0...1.25)
                        .accentColor(BroadcastColors.programRed)
                        .frame(width: 140)
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 24, height: 140)
            }
            
            // Master dB Readout
            let db = audio.isMasterMuted ? "-∞ dB" : String(format: "%+.1f dB", 20.0 * log10(max(0.001, audio.masterVolume)))
            Text(db)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(BroadcastColors.programRed)
                .frame(width: 70, height: 20)
                .background(Color.black.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 3))
            
            // Master MUTE
            Button(action: {
                audio.isMasterMuted.toggle()
            }) {
                Text(audio.isMasterMuted ? "UNMUTE" : "MASTER MUTE")
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .frame(width: 90, height: 24)
                    .background(audio.isMasterMuted ? BroadcastColors.programRed : BroadcastColors.cardBg)
                    .foregroundColor(audio.isMasterMuted ? .white : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(audio.isMasterMuted ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(width: 115)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.programRed.opacity(0.5), lineWidth: 1.5)
        )
    }
}
