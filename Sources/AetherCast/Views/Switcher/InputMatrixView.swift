import SwiftUI

enum InputFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case cameras = "Cameras"
    case media = "Media"
    case slides = "Slides"
    case other = "Other"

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
    @AppStorage("switcherInputsPerRow") private var inputsPerRow = 4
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

    /// The chosen number per row, limited so a whole input (picture and keys) always fits
    /// the panel's height and its keys always fit its width. Inputs never stretch to fill a row.
    static func grid(in size: CGSize, perRow: Int) -> (columns: Int, tileWidth: CGFloat) {
        let gap: CGFloat = 8, smallest: CGFloat = 184
        let width = max(smallest, size.width - 16)
        let tallest = (size.height - 8 - InputTile.controlsHeight) * 16 / 9 + InputTile.inset * 2
        let wanted = (width - gap * CGFloat(perRow - 1)) / CGFloat(perRow)
        let tile = min(width, max(smallest, min(wanted, tallest))).rounded(.down)
        return (max(1, Int((width + gap) / (tile + gap))), tile)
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
        if appState.isOnAir(input) {
            pendingLiveRemoval = input
        } else {
            appState.removeInput(id: input.id)
        }
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SwitcherSectionHeader(title: "Inputs") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 3) {
                        ForEach(InputFilter.allCases) { option in
                            Button(option.rawValue) { filter = option }
                                .buttonStyle(.consoleKey(lit: filter == option ? Console.selected : nil))
                                .accessibilityAddTraits(filter == option ? .isSelected : [])
                        }
                    }
                    .fixedSize()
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
                }
                .help("Choose which inputs to show")
                .frame(maxWidth: .infinity, alignment: .leading)

                Menu {
                    Picker("Inputs per row", selection: $inputsPerRow) {
                        ForEach(3...8, id: \.self) { Text("\($0) per row").tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    MenuLegend(title: "\(inputsPerRow) / Row")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.consoleKey())
                .fixedSize()
                .help("How many inputs fit across. A small window may show a different number so each input fits.")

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
                            .buttonStyle(.themed(.primary))
                        Button("Use the Sunday Template") { appState.chooseNewSetup(from: .sunday) }
                            .buttonStyle(.themed)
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
                    let grid = Self.grid(in: geo.size, perRow: inputsPerRow)
                    ScrollView {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.fixed(grid.tileWidth), spacing: 8, alignment: .top), count: grid.columns),
                            alignment: .leading,
                            spacing: 8
                        ) {
                            ForEach(filteredInputs) { input in
                                InputTile(
                                    input: input,
                                    appState: appState,
                                    onOpenSettings: { inspectingInputId = input.id },
                                    onRemove: { requestRemoval(of: input) }
                                )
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
                        .padding([.horizontal, .bottom], 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
                Button("Remove Input", role: .destructive) {
                    appState.removeInput(id: input.id)
                    pendingLiveRemoval = nil
                }
            }
            Button("Cancel", role: .cancel) { pendingLiveRemoval = nil }
        } message: {
            if let input = pendingLiveRemoval, appState.programInput?.id != input.id {
                Text("“\(input.name)” is on air now. Removing it takes it off Program. You can undo with ⌘Z.")
            } else if let input = pendingLiveRemoval, let fallback = appState.previewInput, fallback.id != input.id {
                Text("“\(input.name)” is ON AIR. Program falls back to the cued preview, “\(fallback.name)”. You can undo with ⌘Z.")
            } else if let input = pendingLiveRemoval {
                Text("“\(input.name)” is ON AIR. Program falls back to the first input. You can undo with ⌘Z.")
            }
        }
    }
}

/// One input: its name, the picture with a red (Program) or green (Preview) line under it, then its keys.
/// Click the name or picture = Preview, double-click = live. Right-click for everything else.
private struct InputTile: View {
    static let inset: CGFloat = 4
    /// Everything except the picture: name bar, tally line, level line, key row and padding.
    static let controlsHeight: CGFloat = 28 + tallyHeight + 3 + 4 + 29 + inset * 2
    private static let tallyHeight: CGFloat = 5

    let input: VideoInput
    @ObservedObject var appState: AppState
    let onOpenSettings: () -> Void
    let onRemove: () -> Void

    private var isProgram: Bool { appState.programInputIndex == input.channelIndex }
    private var isPreview: Bool { appState.previewInputIndex == input.channelIndex }

    private var tally: Color? {
        isProgram ? Console.redLine : (isPreview ? Console.greenLine : nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text("\(input.channelIndex)")
                        .monospacedDigit()
                        .font(.system(size: 13, weight: .bold))
                    Text(input.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.92) // never below 12pt
                        .allowsTightening(true)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help(input.name)
                    if let tally {
                        Text(isProgram ? "PGM" : "PRV")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(tally)
                            .fixedSize()
                    }
                }
                .foregroundColor(Console.text)
                .padding(.leading, 6)
                .padding(.trailing, 31) // the remove button sits here
                .frame(height: 28)
                .background(Console.key)
                .accessibilityElement(children: .combine)
                .accessibilityValue(isProgram ? "Program" : (isPreview ? "Preview" : ""))

                ZStack {
                    Color.black
                    InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                    LostSource(input: input)
                }
                .aspectRatio(16/9, contentMode: .fit)
                .clipped()

                Rectangle().fill(tally ?? Console.key).frame(height: Self.tallyHeight)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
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
            // Added after the click gestures, so removing an input never also changes Preview.
            .overlay(alignment: .topTrailing) { removeButton }

            TileLevel(inputID: input.id).padding(.top, 3) // clear of the tally line

            HStack(spacing: 3) {
                Button("Cut") { appState.takeInputLive(input.channelIndex) }
                    .buttonStyle(.consoleKey(height: 24))
                    .disabled(isProgram)
                    .help("Put \(input.name) live now")
                if input.type == .videoFile {
                    iconKey("play.fill", isProgram ? "Play again from the start" : "Go live and play from the start") {
                        appState.playLive(input)
                    }
                }
                Spacer(minLength: 0)
                Button("PiP") { appState.togglePictureInPicture(inputId: input.id) }
                    .buttonStyle(.consoleKey(lit: appState.isPictureInPicture(input.id) ? Console.amber : nil, height: 24))
                    .help(appState.isPictureInPicture(input.id) ? "Remove picture-in-picture" : "Show as picture-in-picture")
                    .accessibilityLabel("Picture-in-picture: \(input.name)")
                    .accessibilityValue(appState.isPictureInPicture(input.id) ? "On" : "Off")
                TileMute(inputID: input.id, name: input.name)
                iconKey("gearshape", "Input settings", action: onOpenSettings)
            }
            .frame(height: 29, alignment: .bottom)
        }
        .padding(Self.inset)
        .background(RoundedRectangle(cornerRadius: Console.corner).fill(Console.well))
        .contextMenu { actions }
    }

    private var removeButton: some View {
        Button {
            // After a removal the next input slides under the pointer. Ignore the second
            // click of a double-click so it can't be removed too.
            if let event = NSApp.currentEvent, [.leftMouseUp, .leftMouseDown].contains(event.type), event.clickCount > 1 { return }
            onRemove()
        } label: {
            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
        }
        .buttonStyle(.consoleKey(height: 22, width: 24))
        .padding(3)
        .help(appState.isOnAir(input) ? "Remove. It's on air, so this asks first." : "Remove (⌘Z to undo)")
        .accessibilityLabel("Remove \(input.name)")
    }

    private func iconKey(_ symbol: String, _ help: String, lit: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 11)) }
            .buttonStyle(.consoleKey(lit: lit, height: 24, width: 26))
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
        if LiveSourceHub.canReconnect(input.type) {
            if input.type == .webUrl { Button("Open Page…") { LiveSourceHub.shared.openPage(input) } }
            Button(input.type == .webUrl ? "Reload Page" : "Reconnect") { LiveSourceHub.shared.reconnect(input) }
        }
        Button("Input Settings…", action: onOpenSettings)
        Divider()
        Button("Remove Input", role: .destructive, action: onRemove)
    }
}

/// Covers a tile whose camera, screen or NDI source has stopped. Only the operator sees it:
/// Program holds the last frame.
private struct LostSource: View {
    let input: VideoInput
    @ObservedObject private var hub = LiveSourceHub.shared

    var body: some View {
        if let problem = hub.problem(for: input) {
            VStack(spacing: 8) {
                Text(problem)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Console.amber)
                    .multilineTextAlignment(.center)
                HStack(spacing: 4) {
                    if input.type == .webUrl {
                        Button("Open Page") { hub.openPage(input) }
                            .buttonStyle(.consoleKey(height: 24))
                            .help("Answer a question, sign in or skip an ad, then close the page.")
                            .accessibilityLabel("Open the page for \(input.name)")
                    }
                    Button(input.type == .webUrl ? "Reload" : "Reconnect") { hub.reconnect(input) }
                        .buttonStyle(.consoleKey(height: 24))
                        .help("Open \(input.name) again. It keeps its place and settings.")
                        .accessibilityLabel("Reconnect \(input.name)")
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.78))
        }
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
            .buttonStyle(.consoleKey(lit: isMuted ? Console.red : nil, height: 24, width: 26))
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
