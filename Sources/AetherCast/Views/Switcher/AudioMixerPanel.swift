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
                            right: channel.peakLevelRight,
                            processing: Binding(get: { audio.processing(for: channel.source) },
                                                set: { audio.setProcessing($0, for: channel.source) })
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
    /// nil for Main.
    var processing: Binding<ChannelProcessing>? = nil
    @State private var isToneOpen = false

    var body: some View {
        VStack(spacing: 6) {
            Text(name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isMuted ? Console.textDim : Console.text)
                .lineLimit(1)
                .help(help)
            if let processing {
                Button(processing.wrappedValue.isOff ? "TONE" : processing.wrappedValue.presetName.uppercased()) { isToneOpen = true }
                    .buttonStyle(.consoleKey(lit: processing.wrappedValue.isOff ? nil : Console.selected, fillsWidth: true))
                    .help("Low cut, EQ, compressor and noise gate for \(name)")
                    .popover(isPresented: $isToneOpen, arrowEdge: .leading) {
                        ToneControls(name: name, settings: processing).padding(16).frame(width: 300)
                    }
            }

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

/// Tone and level for one channel, with simple presets.
struct ToneControls: View {
    let name: String
    @Binding var settings: ChannelProcessing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.system(size: 14, weight: .semibold))
            Picker("Preset", selection: Binding(
                get: { settings.presetName },
                set: { name in
                    switch name {
                    case "Speech": settings = .speech
                    case "Music": settings = .music
                    case "Off": settings = .off
                    default: break
                    }
                })) {
                Text("Off").tag("Off")
                Text("Speech").tag("Speech")
                Text("Music").tag("Music")
                if settings.presetName == "Custom" { Text("Custom").tag("Custom") }
            }
            .pickerStyle(.segmented)
            Toggle("Low cut, below \(Int(settings.lowCutHz)) Hz", isOn: $settings.lowCut)
            if settings.lowCut {
                Slider(value: $settings.lowCutHz, in: 40...200, step: 10).labelsHidden().accessibilityLabel("Low cut frequency")
            }
            gain("Low", $settings.lowGain)
            gain("Middle", $settings.midGain)
            gain("High", $settings.highGain)
            Toggle("Compressor: evens out loud and quiet", isOn: $settings.compressor)
            Toggle("Noise gate: quiets the room between phrases", isOn: $settings.gate)
            Text("Speech suits a preacher's microphone. Music only removes rumble.")
                .font(.system(size: 12)).foregroundColor(.secondary)
        }
        .toggleStyle(.checkbox)
        .font(.system(size: 13))
    }

    private func gain(_ label: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(label).frame(width: 52, alignment: .leading)
            Slider(value: value, in: -12...12, step: 1)
            Text(String(format: "%+.0f dB", value.wrappedValue)).monospacedDigit().frame(width: 52, alignment: .trailing)
        }
    }
}
