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
                    Button("SOLO") { isSolo.wrappedValue.toggle() }
                        .buttonStyle(.consoleKey(lit: isSolo.wrappedValue ? BroadcastColors.overlayAmber : nil))
                        .help("Hear only this source (and any others on Solo)")
                        .accessibilityLabel("Solo \(name)")
                        .accessibilityValue(isSolo.wrappedValue ? "On" : "Off")
                }
                Button("MUTE") { isMuted.toggle() }
                    .buttonStyle(.consoleKey(lit: isMuted ? BroadcastColors.programRed : nil))
                    .help(isMuted ? "Turn \(name) back on" : "Mute \(name)")
                    .accessibilityLabel("Mute \(name)")
                    .accessibilityValue(isMuted ? "On" : "Off")
            }

            HStack(spacing: 10) {
                VStack(spacing: 3) {
                    ConsoleFader(label: "\(name) volume", value: $volume, range: 0...1.25)
                    ConsoleMeter(level: left)
                    ConsoleMeter(level: right)
                }
                .opacity(isMuted ? 0.45 : 1)
                Text("\(Int((volume * 100).rounded()))%")
                    .monospacedDigit()
                    .font(AetherType.ui(12))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .frame(width: 50, alignment: .trailing)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
    }
}
