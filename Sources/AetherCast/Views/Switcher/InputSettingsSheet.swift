import SwiftUI
import AppKit

/// One input's settings beside a large live picture. Every control here changes
/// the real output; anything that doesn't apply to this kind of input isn't shown.
public struct InputSettingsSheet: View {
    @Binding public var input: VideoInput
    @ObservedObject public var appState: AppState
    @ObservedObject private var hub = LiveSourceHub.shared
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
        [.camera, .screen, .ndi, .webUrl, .videoFile, .image].contains(input.type)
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
                        note(WebInputLink.soundNote)
                    }
                    Spacer(minLength: 0)
                }
                .padding(22)
                .frame(maxWidth: .infinity)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        if hasSource { sourceSection }
                        if input.type == .camera || input.type == .ndi {
                            PTZSection(inputID: input.id, isLive: isLive)
                        }
                        framingSection
                        colourSection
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
                .buttonStyle(.themed)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.themed(.primary))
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

    private var reconnectRow: some View {
        HStack(spacing: 10) {
            if input.type == .webUrl {
                Button("Open Page") { hub.openPage(input) }
                    .buttonStyle(.themed)
            }
            Button(input.type == .webUrl ? "Reload" : "Reconnect") { hub.reconnect(input) }
                .buttonStyle(.themed)
            if let problem = hub.problem(for: input) {
                Text((input.type == .screen ? hub.screenCaptureError : nil) ?? problem)
                    .font(AetherType.ui(13))
                    .foregroundColor(BroadcastColors.overlayAmber)
            }
        }
    }

    @ViewBuilder private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Source")

            switch input.type {
            case .camera, .screen, .ndi:
                DeviceSourcePicker(input: $input)
                reconnectRow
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
                        .buttonStyle(.themed)
                        .disabled(WebInputLink.normalized(webLink) == nil
                                  || WebInputLink.normalized(webLink) == input.webURLString)
                }
                reconnectRow
            case .videoFile:
                reconnectRow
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
                        .buttonStyle(.themed)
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
                    .buttonStyle(.themed)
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

/// Moves a network PTZ camera with VISCA: arrows, zoom and presets 1 to 6.
struct PTZSection: View {
    let inputID: UUID
    let isLive: Bool
    @ObservedObject private var ptz = PTZControl.shared
    @State private var host = ""
    @State private var wire = PTZAddress.Wire.udp
    @State private var speed = 0.5
    /// One move at a time: a second press while one is held is ignored.
    @State private var isHolding = false
    @State private var presetToSave: Int?
    @State private var presetToRecall: Int?

    private var address: PTZAddress? { ptz.address(for: inputID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Camera Control")
                .font(AetherType.ui(13, .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
            HStack(spacing: 8) {
                TextField("Camera IP address", text: $host)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(save)
                Picker("", selection: $wire) {
                    ForEach(PTZAddress.Wire.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 150)
                .onChange(of: wire) { _, _ in if address != nil { save() } }
            }
            if address == nil {
                Text("For a PTZ camera on the network. Type its address and press Return. Most cameras use VISCA over UDP; Sony uses its own.")
                    .font(AetherType.ui(12)).foregroundColor(BroadcastColors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if let problem = ptz.problems[inputID] {
                    Text(problem).font(AetherType.ui(12)).foregroundColor(BroadcastColors.programRed)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if isLive {
                    Text("This camera is live: moves are seen on air.")
                        .font(AetherType.ui(12, .semibold)).foregroundColor(BroadcastColors.programRed)
                }
                HStack(alignment: .top, spacing: 18) {
                    pad
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            hold("Zoom out", systemImage: "minus.magnifyingglass", start: { zoom(false) }, end: { zoom(nil) })
                            hold("Zoom in", systemImage: "plus.magnifyingglass", start: { zoom(true) }, end: { zoom(nil) })
                        }
                        Text("Speed").font(AetherType.ui(12)).foregroundColor(BroadcastColors.textMuted)
                        Slider(value: $speed, in: 0.1...1).frame(width: 120)
                    }
                }
                Text("Presets").font(AetherType.ui(12)).foregroundColor(BroadcastColors.textMuted)
                HStack(spacing: 6) {
                    ForEach(1...6, id: \.self) { n in
                        Button("\(n)") {
                            if isLive { presetToRecall = n } else { ptz.send(VISCA.recall(n), to: inputID) }
                        }
                        .buttonStyle(.themed)
                        .help("Move to preset \(n)")
                        .contextMenu { Button("Save Current Position as Preset \(n)…") { presetToSave = n } }
                    }
                }
                Text("Right-click a number to save the camera's current position there.")
                    .font(AetherType.ui(12)).foregroundColor(BroadcastColors.textMuted)
            }
        }
        .onAppear {
            host = address?.host ?? ""
            wire = address?.wire ?? .udp
        }
        .confirmationDialog("Save this position as preset \(presetToSave ?? 0)?",
                            isPresented: Binding(get: { presetToSave != nil }, set: { if !$0 { presetToSave = nil } }),
                            titleVisibility: .visible) {
            Button("Save Preset") { if let n = presetToSave { ptz.send(VISCA.store(n), to: inputID) }; presetToSave = nil }
            Button("Cancel", role: .cancel) { presetToSave = nil }
        } message: {
            Text("This replaces what the camera has stored there.")
        }
        .confirmationDialog("Move the live camera to preset \(presetToRecall ?? 0)?",
                            isPresented: Binding(get: { presetToRecall != nil }, set: { if !$0 { presetToRecall = nil } }),
                            titleVisibility: .visible) {
            Button("Move on Air") { if let n = presetToRecall { ptz.send(VISCA.recall(n), to: inputID) }; presetToRecall = nil }
            Button("Cancel", role: .cancel) { presetToRecall = nil }
        } message: {
            Text("The move will be seen on Program. Moving it while it's in Preview is usually better.")
        }
    }

    private func save() {
        let trimmed = host.trimmingCharacters(in: .whitespaces)
        ptz.setAddress(trimmed.isEmpty ? nil : PTZAddress(host: trimmed, wire: wire), for: inputID)
    }

    private func zoom(_ zoomIn: Bool?) {
        ptz.send(VISCA.zoom(in: zoomIn, speed: speed), to: inputID)
    }

    private var pad: some View {
        let rows: [[VISCA.Direction?]] = [[.upLeft, .up, .upRight], [.left, nil, .right], [.downLeft, .down, .downRight]]
        return VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { c in
                        if let direction = rows[r][c] {
                            hold(label(direction), systemImage: symbol(direction),
                                 start: { ptz.send(VISCA.drive(direction, speed: speed), to: inputID) },
                                 end: { ptz.send(VISCA.stop(), to: inputID) })
                        } else {
                            key("house")
                                .onTapGesture { ptz.send(VISCA.home(), to: inputID) }
                                .help("Home position")
                                .accessibilityLabel("Home position")
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { ptz.send(VISCA.home(), to: inputID) }
                        }
                    }
                }
            }
        }
    }

    /// Moves while held; stops on release.
    private func hold(_ label: String, systemImage: String, start: @escaping () -> Void, end: @escaping () -> Void) -> some View {
        key(systemImage)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !isHolding { isHolding = true; start() } }
                .onEnded { _ in isHolding = false; end() })
            .help(label)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { start(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: end) }
    }

    private func key(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.cardBg))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(BroadcastColors.borderMedium))
            .contentShape(Rectangle())
    }

    private func label(_ d: VISCA.Direction) -> String {
        switch d {
        case .up: return "Tilt up"
        case .down: return "Tilt down"
        case .left: return "Pan left"
        case .right: return "Pan right"
        case .upLeft: return "Up and left"
        case .upRight: return "Up and right"
        case .downLeft: return "Down and left"
        case .downRight: return "Down and right"
        }
    }

    private func symbol(_ d: VISCA.Direction) -> String {
        switch d {
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        case .upLeft: return "arrow.up.left"
        case .upRight: return "arrow.up.right"
        case .downLeft: return "arrow.down.left"
        case .downRight: return "arrow.down.right"
        }
    }
}
