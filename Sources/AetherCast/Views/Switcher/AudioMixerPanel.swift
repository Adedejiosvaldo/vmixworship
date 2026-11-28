import SwiftUI

/// Audio on the Switcher's side panel: one readable row per source, real levels only.
public struct AudioMixerPanel: View {
    @ObservedObject public var audio: AudioMixerEngine

    public init(audio: AudioMixerEngine) {
        self.audio = audio
    }

    public var body: some View {
        VStack(spacing: 0) {
            SwitcherSectionHeader(title: "Audio") { EmptyView() }

            VStack(spacing: 0) {
                    AudioRow(
                        name: "Main",
                        detail: "Everything you send out",
                        volume: $audio.masterVolume,
                        isMuted: $audio.isMasterMuted,
                        isSolo: nil,
                        left: audio.masterPeakLeft,
                        right: audio.masterPeakRight
                    )

                    ForEach(audio.channels) { channel in
                        Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)
                            .padding(.leading, 14)
                        AudioRow(
                            name: channel.name,
                            detail: channel.audioFollowVideo ? "On only while its input is live" : nil,
                            volume: binding(channel, \.volume),
                            isMuted: binding(channel, \.isMuted),
                            isSolo: binding(channel, \.isSolo),
                            left: channel.peakLevelLeft,
                            right: channel.peakLevelRight
                        )
                    }
            }
        }
    }

    /// Looked up by id, because channels come and go as inputs are added and removed.
    private func binding<Value>(_ channel: AudioChannel, _ keyPath: WritableKeyPath<AudioChannel, Value>) -> Binding<Value> {
        Binding(
            get: { (audio.channels.first { $0.id == channel.id } ?? channel)[keyPath: keyPath] },
            set: { value in
                guard let index = audio.channels.firstIndex(where: { $0.id == channel.id }) else { return }
                audio.channels[index][keyPath: keyPath] = value
            }
        )
    }
}

private struct AudioRow: View {
    let name: String
    let detail: String?
    @Binding var volume: Double
    @Binding var isMuted: Bool
    let isSolo: Binding<Bool>?
    let left: Float
    let right: Float

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(AetherType.ui(13, .semibold))
                        .foregroundColor(isMuted ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(name)
                    if let detail {
                        Text(detail)
                            .font(AetherType.ui(11))
                            .foregroundColor(BroadcastColors.textMuted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)

                if let isSolo {
                    Toggle("Solo", isOn: isSolo)
                        .toggleStyle(.button)
                        .tint(BroadcastColors.overlayAmber)
                        .help("Hear only this source (and any others on Solo)")
                }
                Toggle(isMuted ? "Muted" : "Mute", isOn: $isMuted)
                    .toggleStyle(.button)
                    .tint(BroadcastColors.programRed)
                    .help(isMuted ? "Turn \(name) back on" : "Mute \(name)")
            }
            .controlSize(.regular)

            HStack(spacing: 10) {
                VStack(spacing: 4) {
                    Slider(value: $volume, in: 0.0...1.25)
                        .controlSize(.small)
                        .accessibilityLabel("\(name) volume")
                    LevelBar(level: left)
                    LevelBar(level: right)
                }
                .opacity(isMuted ? 0.45 : 1)
                Text("\(Int((volume * 100).rounded()))%")
                    .monospacedDigit()
                    .font(AetherType.ui(12))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .frame(width: 50, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

/// One thin level bar. Turns amber when loud and red when it is about to distort.
private struct LevelBar: View {
    let level: Float

    var body: some View {
        GeometryReader { geo in
            let value = CGFloat(min(max(level, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(BroadcastColors.track)
                Capsule()
                    .fill(value > 0.9 ? BroadcastColors.vuRed : (value > 0.7 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen))
                    .frame(width: geo.size.width * value)
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}
