import SwiftUI

/// Audio as upright channel strips, like a mixing desk. Real levels only.
public struct AudioMixerPanel: View {
    @ObservedObject public var audio: AudioMixerEngine
    /// As wide as its strips, up to this; then the strips scroll.
    let maxWidth: CGFloat

    public init(audio: AudioMixerEngine, maxWidth: CGFloat) {
        self.audio = audio
        self.maxWidth = maxWidth
    }

    public var body: some View {
        VStack(spacing: 0) {
            SwitcherSectionHeader(title: "Audio") { EmptyView() }

            if let problem = audio.problem {
                Button { AppState.shared.openSettings(.audio) } label: {
                    Text(problem)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .multilineTextAlignment(.leading)
                        .lineLimit(4)
                        .minimumScaleFactor(0.92)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: Console.corner).fill(Console.amber))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding([.horizontal, .bottom], 8)
                .help("\(problem) Click to open Audio settings.")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ChannelStrip(
                        name: "Main",
                        help: "Everything you send out",
                        volume: $audio.masterVolume,
                        isMuted: $audio.isMasterMuted,
                        left: audio.masterPeakLeft,
                        right: audio.masterPeakRight
                    )
                    ForEach(audio.channels) { channel in
                        ChannelStrip(
                            name: channel.name,
                            help: channel.audioFollowVideo ? "\(channel.name): on only while its input is live" : channel.name,
                            volume: binding(channel, \.volume),
                            isMuted: binding(channel, \.isMuted),
                            left: channel.peakLevelLeft,
                            right: channel.peakLevelRight
                        )
                    }
                }
                .padding([.horizontal, .bottom], 8)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: min(maxWidth, CGFloat(audio.channels.count + 1) * 88 + 12))
        .consolePlate()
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

private struct ChannelStrip: View {
    let name: String
    let help: String
    @Binding var volume: Double
    @Binding var isMuted: Bool
    let left: Float
    let right: Float

    var body: some View {
        VStack(spacing: 6) {
            Text(name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isMuted ? Console.textDim : Console.text)
                .lineLimit(1)
                .help(help)

            HStack(spacing: 6) {
                ConsoleFader(label: "\(name) volume", value: $volume, range: 0...1.25)
                HStack(spacing: 2) {
                    ConsoleMeter(level: left, isVertical: true)
                    ConsoleMeter(level: right, isVertical: true)
                }
            }
            .opacity(isMuted ? 0.45 : 1)
            .frame(minHeight: 40, maxHeight: .infinity)

            Text("\(Int((volume * 100).rounded()))%")
                .monospacedDigit()
                .font(.system(size: 12))
                .foregroundColor(Console.textDim)

            Button("MUTE") { isMuted.toggle() }
                .buttonStyle(.consoleKey(lit: isMuted ? Console.red : nil, fillsWidth: true))
                .help(isMuted ? "Turn \(name) back on" : "Mute \(name)")
                .accessibilityLabel("Mute \(name)")
                .accessibilityValue(isMuted ? "On" : "Off")
        }
        .padding(6)
        .frame(width: 84)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Console.corner).strokeBorder(Console.edge, lineWidth: 1))
    }
}
