import SwiftUI
import AppKit

/// One input's settings beside a large live picture. Every control here changes
/// the real output; anything that doesn't apply to this kind of input isn't shown.
public struct InputSettingsSheet: View {
    @Binding public var input: VideoInput
    @ObservedObject public var appState: AppState
    @Environment(\.dismiss) private var dismiss

    /// Edited separately so a half-typed link never reloads the picture.
    @State private var webLink: String
    @State private var isConfirmingRemoval = false

    public init(input: Binding<VideoInput>, appState: AppState) {
        self._input = input
        self.appState = appState
        _webLink = State(initialValue: input.wrappedValue.webURLString ?? "")
    }

    private var isLive: Bool { appState.programInput?.id == input.id }

    /// Only these kinds have a picture shape of their own to fit or fill.
    private var canFill: Bool {
        [.camera, .screen, .ndi, .videoFile, .image].contains(input.type)
    }

    private var hasSource: Bool {
        [.camera, .screen, .ndi, .webUrl, .motionLoop].contains(input.type) || input.fileURL != nil
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                TextField("Name", text: $input.name, prompt: Text("Name this input"))
                    .textFieldStyle(.plain)
                    .font(AetherType.content(22, .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                Text("Input \(input.channelIndex) · \(input.type.title)")
                    .font(AetherType.ui(13))
                    .foregroundColor(BroadcastColors.textMuted)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)

            Divider()

            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack {
                        Color.black
                        InputRendererView(input: input, appState: appState, isProgramBus: false)
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isLive ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: isLive ? 2 : 1)
                    )

                    if isLive {
                        Text("Live now. Changes show straight away.")
                            .font(AetherType.ui(13, .semibold))
                            .foregroundColor(BroadcastColors.programRed)
                    }
                    if input.type == .videoFile {
                        Toggle("Repeat when it ends", isOn: $input.isLooping)
                            .toggleStyle(.checkbox)
                        note("It waits at the start, plays when it goes live, and rewinds when it comes off. Its sound plays only while it's live. Set the volume in the Audio panel.")
                    }
                    if input.type == .webUrl {
                        note(WebInputLink.outputWarning, isWarning: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(22)
                .frame(maxWidth: .infinity)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        if hasSource { sourceSection }
                        if input.type != .webUrl {
                            framingSection
                            colourSection
                        }
                    }
                    .padding(22)
                }
                .frame(width: 380)
            }
            .background(BroadcastColors.canvasBg)

            Divider()

            HStack {
                Button("Remove Input…", role: .destructive) {
                    if isLive { isConfirmingRemoval = true } else { remove() }
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.cancelAction)
            }
            .controlSize(.large)
            .padding(.horizontal, 22)
            .frame(height: 58)
        }
        .frame(width: 920, height: 620)
        .background(BroadcastColors.panelBg)
        .confirmationDialog("Remove “\(input.name)” while it's live?", isPresented: $isConfirmingRemoval, titleVisibility: .visible) {
            Button("Remove Live Input", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Another input will go live in its place. You can undo with ⌘Z.")
        }
        .onDisappear { appState.triggerAutoSave() }
    }

    private func remove() {
        let id = input.id
        dismiss()
        appState.removeInput(id: id)
    }

    // MARK: Source

    @ViewBuilder private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Source")

            switch input.type {
            case .camera, .screen, .ndi:
                DeviceSourcePicker(input: $input)
            case .motionLoop:
                Picker("Background", selection: $input.motionSeed) {
                    ForEach(motionChoices) { Text($0.shortTitle).tag($0.rawValue) }
                }
                .labelsHidden()
            case .webUrl:
                HStack(spacing: 8) {
                    TextField("Paste a link", text: $webLink)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(useLink)
                    Button("Use Link", action: useLink)
                        .buttonStyle(.bordered)
                        .disabled(WebInputLink.normalized(webLink) == nil
                                  || WebInputLink.normalized(webLink) == input.webURLString)
                }
            default:
                EmptyView()
            }

            if let url = input.fileURL {
                let exists = FileManager.default.fileExists(atPath: url.path)
                HStack(spacing: 10) {
                    Text(url.lastPathComponent)
                        .font(AetherType.ui(13))
                        .foregroundColor(BroadcastColors.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(url.path)
                    Spacer(minLength: 4)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .fixedSize()
                        .disabled(!exists)
                }
                if !exists {
                    note("This file has been moved or deleted. Put it back, or remove this input and add the file again.", isWarning: true)
                }
            }
        }
    }

    /// Keeps an older input's own pattern in the list, so the menu always shows the truth.
    private var motionChoices: [SyntheticPatternType] {
        let current = SyntheticPatternType(rawValue: input.motionSeed) ?? .celestialNebula
        let choices = SyntheticPatternType.backgrounds
        return choices.contains(current) ? choices : choices + [current]
    }

    private func useLink() {
        guard let link = WebInputLink.normalized(webLink) else { return }
        webLink = link
        input.webURLString = link
    }

    // MARK: Framing

    private var isFramingChanged: Bool {
        input.zoom != 1 || input.panX != 0 || input.panY != 0
    }

    private var framingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Framing", canReset: isFramingChanged) {
                input.zoom = 1
                input.panX = 0
                input.panY = 0
            }
            if canFill {
                Picker("Shape", selection: Binding(
                    get: { input.aspectRatioMode == .fill },
                    set: { input.aspectRatioMode = $0 ? .fill : .fit }
                )) {
                    Text("Show All").tag(false)
                    Text("Fill Screen").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Show All may leave black edges. Fill Screen trims the picture to fit.")
            }
            slider("Zoom", $input.zoom, 1...2.5, value: "\(Int((input.zoom * 100).rounded()))%")
            slider("Left / right", $input.panX, -150...150, value: signed(input.panX))
            slider("Up / down", $input.panY, -150...150, value: signed(input.panY))
        }
    }

    // MARK: Colour

    private var isColourChanged: Bool {
        input.brightness != 0 || input.contrast != 1 || input.saturation != 1
    }

    private var colourSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Colour", canReset: isColourChanged) {
                input.brightness = 0
                input.contrast = 1
                input.saturation = 1
            }
            slider("Brightness", $input.brightness, -0.5...0.5, value: signed(input.brightness * 100))
            slider("Contrast", $input.contrast, 0.5...2, value: "\(Int((input.contrast * 100).rounded()))%")
            slider("Colour strength", $input.saturation, 0...2, value: "\(Int((input.saturation * 100).rounded()))%")
        }
    }

    // MARK: Building blocks

    private func signed(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return rounded > 0 ? "+\(rounded)" : "\(rounded)"
    }

    private func heading(_ title: String, canReset: Bool = false, reset: (() -> Void)? = nil) -> some View {
        HStack {
            Text(title)
                .font(AetherType.ui(13, .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
            Spacer()
            if let reset {
                Button("Reset", action: reset)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canReset)
                    .accessibilityLabel("Reset \(title)")
            }
        }
    }

    private func slider(_ title: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .foregroundColor(BroadcastColors.textSecondary)
                Spacer()
                Text(value)
                    .monospacedDigit()
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            .font(AetherType.ui(13))
            Slider(value: binding, in: range)
                .controlSize(.small)
                .accessibilityLabel(title)
        }
    }

    private func note(_ text: String, isWarning: Bool = false) -> some View {
        Text(text)
            .font(AetherType.ui(12))
            .foregroundColor(isWarning ? BroadcastColors.overlayAmber : BroadcastColors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Switches a camera, screen or NDI input to another device after it was added.
private struct DeviceSourcePicker: View {
    @Binding var input: VideoInput
    @ObservedObject private var hub = LiveSourceHub.shared

    private var devices: [(id: String, name: String)] {
        switch input.type {
        case .camera: return hub.cameras.map { ($0.id, $0.localizedName) }
        case .screen: return hub.displays.map { ($0.id, $0.name) }
        default: return hub.ndiSources.map { ($0, $0) }
        }
    }

    var body: some View {
        let current = input.deviceID ?? ""
        Picker("Device", selection: Binding(
            get: { current },
            set: { input.deviceID = $0.isEmpty ? nil : $0 }
        )) {
            if input.type != .ndi || current.isEmpty {
                Text(input.type == .ndi ? "Choose a source" : "Default").tag("")
            }
            ForEach(devices, id: \.id) { Text($0.name).tag($0.id) }
            if !current.isEmpty && !devices.contains(where: { $0.id == current }) {
                Text("Not connected").tag(current)
            }
        }
        .labelsHidden()
        .onAppear { hub.refreshDevices() }
    }
}
