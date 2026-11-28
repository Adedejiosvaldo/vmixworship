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
    @AppStorage("switcherInputSize") private var tileSize: Double = 200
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

    /// Starts from the chosen size, then goes a little smaller if that fills the height
    /// with another row instead of leaving it empty.
    static func grid(in size: CGSize, preferred: CGFloat) -> (columns: Int, rows: Int, tileHeight: CGFloat) {
        let gap: CGFloat = 6, smallest: CGFloat = 168 // room for every key on a video tile
        let width = max(1, size.width - 16), height = max(1, size.height - 8)
        let base = max(1, Int((width + gap) / (preferred + gap)))
        func layout(_ columns: Int) -> (columns: Int, rows: Int, tileHeight: CGFloat, width: CGFloat) {
            let tile = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)
            let tileHeight = tile * 9 / 16 + InputTile.controlsHeight
            return (columns, Int((height + gap) / (tileHeight + gap)), tileHeight, tile)
        }
        func empty(_ l: (columns: Int, rows: Int, tileHeight: CGFloat, width: CGFloat)) -> CGFloat {
            height - CGFloat(l.rows) * (l.tileHeight + gap)
        }
        let start = layout(base)
        let best = (base...(base + 3)).map(layout)
            .filter { $0.columns == base || $0.width >= smallest }
            .min { empty($0) < empty($1) } ?? start
        // Only shrink when it earns a whole extra row.
        let chosen = best.rows > start.rows ? best : start
        return (chosen.columns, chosen.rows, chosen.tileHeight)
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
                    MenuLegend(title: filter.rawValue)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.consoleKey())
                .fixedSize()
                .help("Choose which inputs to show")

                Menu {
                    Picker("Input size", selection: $tileSize) {
                        Text("Small").tag(170.0)
                        Text("Medium").tag(200.0)
                        Text("Large").tag(260.0)
                    }
                    .pickerStyle(.inline)
                } label: {
                    MenuLegend(title: "Size")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.consoleKey())
                .fixedSize()
                .help("Change how large the input pictures are")

                Button { isAddInputSheetOpen = true } label: { Label("Add Input", systemImage: "plus") }
                    .buttonStyle(.consoleKey())
                    .fixedSize()

                Button { isSidePanelShown.toggle() } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(.consoleKey())
                    .help(isSidePanelShown ? "Hide audio" : "Show audio")
                    .accessibilityLabel(isSidePanelShown ? "Hide audio" : "Show audio")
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
                    let grid = Self.grid(in: geo.size, preferred: CGFloat(tileSize))
                    let columns = grid.columns, rows = grid.rows, tileHeight = grid.tileHeight
                    // Unused positions fill the panel, as on a real switcher. Click one to add.
                    let unused = filter == .all ? max(0, rows * columns - filteredInputs.count) : 0
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: columns),
                                  alignment: .leading, spacing: 6) {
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
                            ForEach(0..<unused, id: \.self) { offset in
                                let number = filteredInputs.count + offset + 1
                                Button { isAddInputSheetOpen = true } label: {
                                    ZStack(alignment: .topLeading) {
                                        RoundedRectangle(cornerRadius: Console.corner).fill(Console.well)
                                        Text("\(number)")
                                            .monospacedDigit()
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(Console.textDim)
                                            .padding(8)
                                        if offset == 0 {
                                            Label("Add Input", systemImage: "plus")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundColor(Console.text)
                                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        }
                                    }
                                    .frame(height: tileHeight)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Add an input")
                                .accessibilityLabel("Add an input")
                                .accessibilityHidden(offset > 0)
                            }
                        }
                        .padding([.horizontal, .bottom], 8)
                    }
                }
            }
        }
        .consolePlate()
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Console.selected, lineWidth: 2)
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
    /// Name bar, level line and key row around the picture.
    static let controlsHeight: CGFloat = 28 + 4 + 30 + 8

    let input: VideoInput
    @ObservedObject var appState: AppState
    let onOpenSettings: () -> Void
    let onRemove: () -> Void

    private var isProgram: Bool { appState.programInputIndex == input.channelIndex }
    private var isPreview: Bool { appState.previewInputIndex == input.channelIndex }

    private var tally: (fill: Color, line: Color)? {
        isProgram ? (Console.red, Console.redLine) : (isPreview ? (Console.green, Console.greenLine) : nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                TallyBadge(text: isProgram ? "\(input.channelIndex) PGM" : (isPreview ? "\(input.channelIndex) PRV" : "\(input.channelIndex)"),
                           color: tally?.fill ?? Console.keyNumber)
                Text(input.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Console.text)
                    .lineLimit(1)
                    .help(input.name)
                Spacer(minLength: 0)
            }
            .frame(height: 28)
            .accessibilityElement(children: .combine)
            .accessibilityValue(isProgram ? "Program" : (isPreview ? "Preview" : ""))

            ZStack {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3)
                .strokeBorder(tally?.line ?? Console.edge, lineWidth: tally == nil ? 1 : 2)
                .allowsHitTesting(false))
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

            HStack(spacing: 3) {
                Button("Cut") { appState.takeInputLive(input.channelIndex) }
                    .buttonStyle(.consoleKey(height: 22))
                    .disabled(isProgram)
                    .help("Put \(input.name) live now")
                if input.type == .videoFile {
                    iconKey("play.fill", isProgram ? "Play again from the start" : "Go live and play from the start") {
                        appState.playLive(input)
                    }
                }
                Spacer(minLength: 0)
                iconKey("pip", appState.isPictureInPicture(input.id) ? "Remove picture-in-picture" : "Show as picture-in-picture",
                        lit: appState.isPictureInPicture(input.id) ? Console.amber : nil) {
                    appState.togglePictureInPicture(inputId: input.id)
                }
                TileMute(inputID: input.id, name: input.name)
                iconKey("gearshape", "Input settings", action: onOpenSettings)
            }
            .frame(height: 30)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: Console.corner).fill(Console.well))
        .contextMenu { actions }
    }

    private func iconKey(_ symbol: String, _ help: String, lit: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 11)) }
            .buttonStyle(.consoleKey(lit: lit, height: 22, width: 26))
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
        } else {
            Color.clear.frame(height: 4) // same height, so silent and sounding tiles line up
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
                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 11))
            }
            .buttonStyle(.consoleKey(lit: isMuted ? Console.red : nil, height: 22, width: 26))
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
