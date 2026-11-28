import SwiftUI

enum InputFilter: String, CaseIterable, Identifiable {
    case all = "All Inputs"
    case cameras = "Cameras & Screens"
    case media = "Media"
    case slides = "Slides"
    case other = "Countdowns & Test"

    var id: String { rawValue }

    func includes(_ type: InputType) -> Bool {
        switch self {
        case .all: return true
        case .cameras: return [.camera, .screen, .ndi].contains(type)
        case .media: return [.videoFile, .image, .webUrl, .motionLoop].contains(type)
        case .slides: return type == .presentation
        case .other: return [.countdown, .colorBars, .solidColor].contains(type)
        }
    }
}

public struct InputMatrixView: View {
    @ObservedObject public var appState: AppState
    @AppStorage("switcherTileSize") private var tileSize: Double = 230
    @AppStorage("switcherSidePanel") private var isSidePanelShown = true
    @State private var filter: InputFilter = .all
    @State private var isAddInputSheetOpen: Bool = false
    @State private var inspectingInputId: UUID?
    @State private var isDropTargeted = false
    @State private var draggedInputId: UUID?
    /// Set when the operator removes an input that is currently ON AIR; the
    /// confirmation dialog then stands between the operator and the projector.
    @State private var pendingLiveRemoval: VideoInput?

    private var filteredInputs: [VideoInput] {
        appState.inputs.filter { filter.includes($0.type) }
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    /// Fills the row. With only a few inputs the tiles grow into the empty space,
    /// up to what fits without scrolling.
    private func columns(in size: CGSize) -> [GridItem] {
        let spacing: CGFloat = 8
        let width = max(1, size.width - 2 * spacing)
        let tile = max(190, CGFloat(tileSize))
        let fitting = max(1, Int((width + spacing) / (tile + spacing)))
        let count = filteredInputs.count
        guard count < fitting else {
            return Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: fitting)
        }
        let byWidth = (width - CGFloat(count - 1) * spacing) / CGFloat(count)
        let byHeight = (size.height - 2 * spacing - InputTile.controlsHeight) * 16 / 9
        let grown = max(tile, min(byWidth, byHeight, tile * 2.4))
        return Array(repeating: GridItem(.fixed(grown), spacing: spacing, alignment: .top), count: count)
    }

    private func bindingForInput(id: UUID) -> Binding<VideoInput> {
        Binding(
            get: {
                if let input = appState.inputs.first(where: { $0.id == id }) {
                    return input
                }
                return VideoInput(channelIndex: 1, name: "Input", type: .colorBars)
            },
            set: { updated in
                if let idx = appState.inputs.firstIndex(where: { $0.id == id }) {
                    appState.inputs[idx] = updated
                }
            }
        )
    }
    
    private func loadDroppedFiles(_ providers: [NSItemProvider]) {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in appState.addInputs(fromFiles: [url]) }
            }
        }
    }
    
    /// Off-air inputs go straight out (undoable with ⌘Z). An input that is currently
    /// ON AIR gets a confirmation first — removing it changes what the congregation sees.
    private func requestRemoval(of input: VideoInput) {
        if appState.programInput?.id == input.id {
            pendingLiveRemoval = input
        } else {
            appState.removeInput(id: input.id)
        }
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SwitcherSectionHeader(title: "Inputs") {
                Menu {
                    Picker("Show", selection: $filter) {
                        ForEach(InputFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(filter.rawValue, systemImage: "line.3.horizontal.decrease")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.consoleKey())
                .fixedSize()
                .help("Choose which inputs to show")

                HStack(spacing: 6) {
                    Image(systemName: "photo").font(.system(size: 10))
                    Slider(value: $tileSize, in: 190...380)
                        .controlSize(.small)
                        .frame(width: 90)
                        .accessibilityLabel("Input size")
                    Image(systemName: "photo").font(.system(size: 15))
                }
                .foregroundColor(BroadcastColors.textMuted)
                .help("Make the input pictures smaller or larger")

                Button { isAddInputSheetOpen = true } label: { Label("Add Input", systemImage: "plus") }
                    .buttonStyle(.consoleKey())
                    .fixedSize()

                Button { isSidePanelShown.toggle() } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(.consoleKey())
                    .help(isSidePanelShown ? "Hide overlays and audio" : "Show overlays and audio")
                    .accessibilityLabel(isSidePanelShown ? "Hide overlays and audio" : "Show overlays and audio")
            }
            .controlSize(.regular)

            if appState.inputs.isEmpty {
                VStack(spacing: 10) {
                    Text("Add your first camera")
                        .font(AetherType.content(20, .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text("Cameras, screens, slides and videos all go here. You can also drop video and image files in.")
                        .font(AetherType.ui(13))
                        .foregroundColor(BroadcastColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    HStack(spacing: 10) {
                        Button("Add Input…") { isAddInputSheetOpen = true }
                            .buttonStyle(.borderedProminent)
                        Button("Use the Sunday Template") { appState.loadDemoSetup() }
                            .buttonStyle(.bordered)
                    }
                    .padding(.top, 6)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredInputs.isEmpty {
                LibraryEmptyState(
                    title: "Nothing in \(filter.rawValue)",
                    detail: "Your other inputs are hidden by this filter.",
                    actionTitle: "Show All Inputs"
                ) { filter = .all }
            } else {
                GeometryReader { geo in
                    ScrollView {
                        LazyVGrid(columns: columns(in: geo.size), alignment: .leading, spacing: 8) {
                            ForEach(filteredInputs) { input in
                                InputTile(
                                    input: input,
                                    appState: appState,
                                    onOpenSettings: { inspectingInputId = input.id },
                                    onRemove: { requestRemoval(of: input) }
                                )
                                // Drag a tile onto another to reorder.
                                .opacity(draggedInputId == input.id ? 0.4 : 1)
                                .onDrag {
                                    draggedInputId = input.id
                                    return NSItemProvider(object: input.id.uuidString as NSString)
                                }
                                .onDrop(of: [.text], delegate: InputReorderDropDelegate(
                                    targetId: input.id, draggedId: $draggedInputId, appState: appState
                                ))
                            }
                        }
                        .padding(8)
                    }
                }
            }
        }
        .background(BroadcastColors.canvasBg)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(BroadcastColors.accent, lineWidth: 2)
                .overlay(
                    Text("Drop to add as inputs")
                        .font(AetherType.ui(13, .semibold))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.controlTint))
                )
                .opacity(isDropTargeted ? 1 : 0)
                .allowsHitTesting(false)
        )
        .onDrop(of: [.fileURL, .text], isTargeted: Binding(
            get: { isDropTargeted },
            set: { isDropTargeted = $0 && draggedInputId == nil } // only highlight for files
        )) { providers in
            // A tile released on empty space just ends the reorder.
            if draggedInputId != nil {
                draggedInputId = nil
                return true
            }
            loadDroppedFiles(providers)
            return true
        }
        .sheet(isPresented: $isAddInputSheetOpen) {
            AddInputSheet(appState: appState)
        }
        .sheet(isPresented: Binding(
            get: { inspectingInputId != nil },
            set: { if !$0 { inspectingInputId = nil } }
        )) {
            if let id = inspectingInputId {
                InputSettingsSheet(input: bindingForInput(id: id), appState: appState)
            }
        }
        .confirmationDialog(
            "Remove “\(pendingLiveRemoval?.name ?? "")”?",
            isPresented: Binding(
                get: { pendingLiveRemoval != nil },
                set: { if !$0 { pendingLiveRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let input = pendingLiveRemoval {
                Button("Remove from Program", role: .destructive) {
                    appState.removeInput(id: input.id)
                    pendingLiveRemoval = nil
                }
            }
            Button("Cancel", role: .cancel) { pendingLiveRemoval = nil }
        } message: {
            if let input = pendingLiveRemoval, let fallback = appState.previewInput, fallback.id != input.id {
                Text("“\(input.name)” is ON AIR. Program falls back to the cued preview, “\(fallback.name)”. You can undo with ⌘Z.")
            } else if let input = pendingLiveRemoval {
                Text("“\(input.name)” is ON AIR. Program falls back to the first input. You can undo with ⌘Z.")
            }
        }
    }
}

/// One input: its picture, number and name. Click = Preview, double-click = live.
/// Everything else is in one menu (also on right-click), away from the live actions.
private struct InputTile: View {
    static let controlsHeight: CGFloat = 74

    let input: VideoInput
    @ObservedObject var appState: AppState
    let onOpenSettings: () -> Void
    let onRemove: () -> Void

    private var isProgram: Bool { appState.programInputIndex == input.channelIndex }
    private var isPreview: Bool { appState.previewInputIndex == input.channelIndex }

    private var tally: Color? {
        isProgram ? BroadcastColors.programRed : (isPreview ? BroadcastColors.previewGreen : nil)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        VStack(spacing: 0) {
            ZStack {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                if appState.doubleClickSendsToLive {
                    appState.takeInputLive(input.channelIndex)
                } else {
                    appState.selectPreviewInput(input.channelIndex)
                }
            }
            .simultaneousGesture(TapGesture().onEnded {
                appState.selectPreviewInput(input.channelIndex)
            })
            .help(appState.doubleClickSendsToLive ? "Click for Preview, double-click to go live" : "Click for Preview")

            TileLevel(inputID: input.id)

            HStack(spacing: 6) {
                Text("\(input.channelIndex)")
                    .monospacedDigit()
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(BroadcastColors.textSecondary)
                Text(input.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                    .help(input.name)
                Spacer(minLength: 4)
                if appState.isPictureInPicture(input.id) { TallyTag(text: "PiP", color: BroadcastColors.overlayAmber) }
                if isProgram {
                    TallyTag(text: "Live", color: BroadcastColors.programRed)
                } else if isPreview {
                    TallyTag(text: "Preview", color: BroadcastColors.previewGreen)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 30)

            HStack(spacing: 4) {
                Button { appState.takeInputLive(input.channelIndex) } label: { Text("Cut") }
                    .buttonStyle(.consoleKey(height: 26, fillsWidth: true))
                    .disabled(isProgram)
                    .help("Put \(input.name) live now")
                if input.type == .videoFile {
                    iconKey("play.fill", isProgram ? "Play again from the start" : "Go live and play from the start") {
                        appState.playLive(input)
                    }
                }
                iconKey("pip", appState.isPictureInPicture(input.id) ? "Remove picture-in-picture" : "Show as picture-in-picture",
                        lit: appState.isPictureInPicture(input.id) ? BroadcastColors.overlayAmber : nil) {
                    appState.togglePictureInPicture(inputId: input.id)
                }
                TileMute(inputID: input.id, name: input.name)
                iconKey("gearshape", "Input settings", action: onOpenSettings)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        }
        .background(BroadcastColors.panelBg)
        .clipShape(shape)
        .overlay(shape.strokeBorder(tally ?? BroadcastColors.borderMedium, lineWidth: tally == nil ? 1 : 3)
            .allowsHitTesting(false))
        .contextMenu { actions }
    }

    private func iconKey(_ symbol: String, _ help: String, lit: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 12) }
            .buttonStyle(.consoleKey(lit: lit, height: 26))
            .help(help)
            .accessibilityLabel("\(help): \(input.name)")
    }

    @ViewBuilder private var actions: some View {
        Button("Go Live Now") { appState.takeInputLive(input.channelIndex) }
            .disabled(isProgram)
        Button("Put in Preview") { appState.selectPreviewInput(input.channelIndex) }
            .disabled(isPreview)
        Button(appState.isPictureInPicture(input.id) ? "Remove Picture-in-Picture" : "Show as Picture-in-Picture") {
            appState.togglePictureInPicture(inputId: input.id)
        }
        Divider()
        Button("Input Settings…", action: onOpenSettings)
        Divider()
        Button("Remove Input", role: .destructive, action: onRemove)
    }
}

/// Sound level of an input that has sound. Separate from the tile so meter updates
/// never redraw its picture.
private struct TileLevel: View {
    let inputID: UUID
    @ObservedObject private var audio = AudioMixerEngine.shared

    var body: some View {
        if let channel = audio.channels.first(where: { $0.source == .videoInput(inputID) }) {
            ConsoleMeter(level: max(channel.peakLevelLeft, channel.peakLevelRight))
                .padding(.horizontal, 8)
                .padding(.top, 5)
        } else {
            Color.clear.frame(height: 11) // same height, so silent and sounding tiles line up
        }
    }
}

private struct TileMute: View {
    let inputID: UUID
    let name: String
    @ObservedObject private var audio = AudioMixerEngine.shared

    var body: some View {
        if let index = audio.channels.firstIndex(where: { $0.source == .videoInput(inputID) }) {
            let isMuted = audio.channels[index].isMuted
            Button { audio.channels[index].isMuted.toggle() } label: {
                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 12)
            }
            .buttonStyle(.consoleKey(lit: isMuted ? BroadcastColors.programRed : nil, height: 26))
            .help(isMuted ? "Muted. Click to turn its sound back on." : "Mute. It stays muted when it goes live.")
            .accessibilityLabel("Mute \(name)")
            .accessibilityValue(isMuted ? "On" : "Off")
        }
    }
}

/// Reorders inputs while a tile is dragged over another tile.
private struct InputReorderDropDelegate: DropDelegate {
    let targetId: UUID
    @Binding var draggedId: UUID?
    let appState: AppState
    
    func dropEntered(info: DropInfo) {
        guard let draggedId, draggedId != targetId else { return }
        MainActor.assumeIsolated {
            withAnimation(.easeInOut(duration: 0.15)) {
                appState.moveInput(id: draggedId, to: targetId)
            }
        }
    }
    
    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
    
    func performDrop(info: DropInfo) -> Bool {
        draggedId = nil
        return true
    }
}
