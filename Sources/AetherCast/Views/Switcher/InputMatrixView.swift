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
                    Text("\(filter.rawValue) ▾")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.consoleKey())
                .fixedSize()
                .help("Choose which inputs to show")

                HStack(spacing: 6) {
                    Image(systemName: "photo").font(.system(size: 10))
                    Slider(value: $tileSize, in: 150...380)
                        .controlSize(.small)
                        .frame(width: 90)
                        .accessibilityLabel("Input size")
                    Image(systemName: "photo").font(.system(size: 15))
                }
                .foregroundColor(BroadcastColors.textMuted)
                .help("Make the input pictures smaller or larger")

                Button { isAddInputSheetOpen = true } label: { Text("+ Add Input") }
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
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tileSize), spacing: 6)], spacing: 6) {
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
                    .padding(6)
                }
                .frame(maxHeight: .infinity)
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
        let legend = tally.map(Console.legend(on:)) ?? BroadcastColors.textPrimary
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

            // Solid strip: red = live, green = Preview, grey = neither.
            HStack(spacing: 8) {
                Text("\(input.channelIndex)")
                    .monospacedDigit()
                    .font(.system(size: 16, weight: .heavy))
                Text(input.name)
                    .font(AetherType.ui(12, .semibold))
                    .lineLimit(1)
                    .help(input.name)
                Spacer(minLength: 4)
                if appState.isPictureInPicture(input.id) {
                    Text("PIP")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(.black)
                        .padding(.horizontal, 4)
                        .background(BroadcastColors.overlayAmber)
                        .fixedSize()
                }
                if isProgram || isPreview {
                    Text(isProgram ? "LIVE" : "PVW")
                        .font(.system(size: 12, weight: .heavy))
                        .fixedSize()
                        .accessibilityLabel(isProgram ? "Live" : "Preview")
                }
                Menu { actions } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(legend)
                .fixedSize()
                .help("More for \(input.name)")
                .accessibilityLabel("More for \(input.name)")
            }
            .foregroundColor(legend)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(tally ?? BroadcastColors.cardBg)
        }
        .overlay(Rectangle().strokeBorder(tally ?? BroadcastColors.borderBright, lineWidth: tally == nil ? 1 : 3)
            .allowsHitTesting(false))
        .contextMenu { actions }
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
