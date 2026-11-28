import SwiftUI

public enum InputLayoutMode: String, CaseIterable, Identifiable {
    case vertical = "Strips"
    case grid = "Compact Grid"
    
    public var id: String { rawValue }
}

public struct InputMatrixView: View {
    @ObservedObject public var appState: AppState
    @State private var layoutMode: InputLayoutMode = .vertical
    @State private var inputsPerRow: Int = 4
    @State private var isAddInputSheetOpen: Bool = false
    @State private var inspectingInputId: UUID?
    @State private var selectedCategory: String = "All"
    @State private var isDropTargeted = false
    @State private var draggedInputId: UUID?
    /// Set when the X was clicked on an input that is currently ON AIR; the
    /// confirmation dialog then stands between the operator and the projector.
    @State private var pendingLiveRemoval: VideoInput?
    private let categories = ["All", "Cameras", "Media", "Titles", "Worship"]
    
    private var filteredInputs: [VideoInput] {
        if selectedCategory == "All" { return appState.inputs }
        return appState.inputs.filter { input in
            switch selectedCategory {
            case "Cameras": return input.type == .camera || input.type == .screen
            case "Media": return input.type == .videoFile || input.type == .image || input.type == .motionLoop || input.type == .colorBars || input.type == .solidColor
            case "Titles": return input.type == .countdown
            case "Worship": return input.type == .presentation
            default: return true
            }
        }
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
            // Header bar: Title, Category Pills, Layout options, Add Input
            HStack(spacing: 8) {
                Text("Inputs")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BroadcastColors.textSecondary)

                // Category Filter Pills
                HStack(spacing: 2) {
                    ForEach(categories, id: \.self) { cat in
                        Button(action: { selectedCategory = cat }) {
                            Text(cat)
                                .font(.system(size: 11, weight: selectedCategory == cat ? .medium : .regular))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(selectedCategory == cat ? BroadcastColors.cardBg : Color.clear)
                                .foregroundColor(selectedCategory == cat ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .stroke(selectedCategory == cat ? BroadcastColors.borderMedium : Color.clear, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(BroadcastColors.canvasBg)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )

                Spacer()

                Button(action: { isAddInputSheetOpen = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Add Input")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 4.5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5)
                            .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress)

                // Inputs per row selector
                Menu {
                    Button("3 Inputs per Row") { inputsPerRow = 3 }
                    Button("4 Inputs per Row") { inputsPerRow = 4 }
                    Button("5 Inputs per Row") { inputsPerRow = 5 }
                    Button("6 Inputs per Row") { inputsPerRow = 6 }
                } label: {
                    Text("\(inputsPerRow) / row")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 4.5))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )

                // Layout Toggle (Vertical Strips vs Grid)
                HStack(spacing: 2) {
                    Button(action: { layoutMode = .vertical }) {
                        Text("Strips")
                            .font(.system(size: 11, weight: layoutMode == .vertical ? .medium : .regular))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(layoutMode == .vertical ? BroadcastColors.cardBg : Color.clear)
                            .foregroundColor(layoutMode == .vertical ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)

                    Button(action: { layoutMode = .grid }) {
                        Text("Grid")
                            .font(.system(size: 11, weight: layoutMode == .grid ? .medium : .regular))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(layoutMode == .grid ? BroadcastColors.cardBg : Color.clear)
                            .foregroundColor(layoutMode == .grid ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
                .padding(2)
                .background(BroadcastColors.canvasBg)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                )
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(BroadcastColors.panelBg)

            Rectangle()
                .fill(BroadcastColors.borderSubtle)
                .frame(height: 1)
            
            if appState.inputs.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "plus.rectangle.on.rectangle")
                        .font(.system(size: 24, weight: .light))
                        .foregroundColor(BroadcastColors.textMuted)
                    
                    VStack(spacing: 4) {
                        Text("No inputs configured")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(BroadcastColors.textSecondary)
                        Text("Add cameras, screens or slides, or drop video and image files here.")
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    
                    HStack(spacing: 8) {
                        Button(action: {
                            isAddInputSheetOpen = true
                        }) {
                            HStack(spacing: 5) {
                                Image(systemName: "plus")
                                Text("Add Input")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(BroadcastColors.primaryActionBg)
                            .foregroundColor(BroadcastColors.primaryActionFg)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                        
                        Button(action: {
                            appState.loadDemoSetup()
                        }) {
                            Text("Load Church Template")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(BroadcastColors.surfaceBg)
                                .foregroundColor(BroadcastColors.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5)
                                        .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Multi-Row Wrapping Input Grid
                let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: max(1, inputsPerRow))
                
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVGrid(columns: gridColumns, spacing: 10) {
                        ForEach(filteredInputs) { input in
                            Group {
                            if layoutMode == .vertical {
                                InputStripView(
                                    input: input,
                                    appState: appState,
                                    onOpenSettings: {
                                        inspectingInputId = input.id
                                    },
                                    onDelete: {
                                        requestRemoval(of: input)
                                    }
                                )
                            } else {
                                InputCardView(
                                    input: input,
                                    appState: appState,
                                    onOpenSettings: {
                                        inspectingInputId = input.id
                                    },
                                    onDelete: {
                                        requestRemoval(of: input)
                                    }
                                )
                            }
                            }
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
                    .padding(12)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .background(BroadcastColors.canvasBg)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.accent, lineWidth: 2)
                .overlay(
                    Text("Drop to add as inputs")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(8)
                        .background(BroadcastColors.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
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

// Vertical input strip (responsive to grid width)
public struct InputStripView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    public var onOpenSettings: () -> Void
    public var onDelete: () -> Void
    
    private var isProgram: Bool {
        appState.programInputIndex == input.channelIndex
    }
    
    private var isPreview: Bool {
        appState.previewInputIndex == input.channelIndex
    }
    
    private var tallyState: TallyState {
        if isProgram { return .program }
        if isPreview { return .preview }
        return .off
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Strip Header: Status Dot, Channel Index Keycap, Name, Gear, Close X
            HStack(spacing: 6) {
                if tallyState != .off {
                    Circle()
                        .fill(tallyState.color)
                        .frame(width: 6, height: 6)
                }

                Text("\(input.channelIndex)")
                    .monospacedDigit()
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 20, height: 18)
                    .background(
                        RoundedRectangle(cornerRadius: 3.5)
                            .fill(Color.white.opacity(0.06))
                    )
                    .foregroundColor(tallyState != .off ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                
                Text(input.name)
                    .font(.system(size: 12, weight: tallyState != .off ? .medium : .regular))
                    .foregroundColor(tallyState != .off ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .lineLimit(1)
                
                Spacer()
                
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Configure Input Settings")
                
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(BroadcastColors.textMuted)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Remove Input from Studio")
            }
            
            // 16:9 Live Thumbnail Screen
            ZStack(alignment: .topTrailing) {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(
                        isProgram ? BroadcastColors.programRed.opacity(0.8) :
                        isPreview ? BroadcastColors.previewGreen.opacity(0.7) :
                        BroadcastColors.borderSubtle,
                        lineWidth: isProgram || isPreview ? 1.5 : 1
                    )
            )
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                if appState.doubleClickSendsToLive {
                    appState.selectProgramInput(input.channelIndex)
                } else {
                    appState.selectPreviewInput(input.channelIndex)
                }
            }
            .simultaneousGesture(
                TapGesture(count: 1).onEnded {
                    appState.selectPreviewInput(input.channelIndex)
                }
            )
            .help("Click to Preview • Double-click for Program (Live)")
            
            // Footer row: Audio meter + PiP & Cut triggers
            HStack(spacing: 6) {
                let lvl = Float(max(0, min(1, input.audioLevel)))
                HStack(spacing: 1.5) {
                    ForEach(0..<8, id: \.self) { i in
                        let thresh = Float(i + 1) / 8.0
                        let isLit = lvl >= thresh
                        Rectangle()
                            .fill(
                                isLit ?
                                    (i >= 7 ? BroadcastColors.vuRed : (i >= 5 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen)) :
                                    Color.white.opacity(0.06)
                            )
                            .frame(width: 4, height: 3.5)
                    }
                }
                
                if input.audioFollowVideo {
                    Text("AFV")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                
                Spacer()
                
                let isPiP = appState.isPictureInPicture(input.id)
                Button(action: {
                    appState.togglePictureInPicture(inputId: input.id)
                }) {
                    HStack(spacing: 3) {
                        if isPiP {
                            Circle()
                                .fill(BroadcastColors.overlayAmber)
                                .frame(width: 4.5, height: 4.5)
                        }
                        Text("PiP")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(isPiP ? BroadcastColors.cardBg : BroadcastColors.surfaceBg)
                    .foregroundColor(isPiP ? BroadcastColors.textPrimary : BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(isPiP ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.broadcastPress)
                .help("Show this input picture-in-picture over Program")
                
                Button(action: {
                    appState.selectProgramInput(input.channelIndex)
                }) {
                    Text("Cut")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(BroadcastColors.surfaceBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.broadcastPress)
                .help("Hard cut directly to Program")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(BroadcastColors.panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(
                    isProgram ? BroadcastColors.programRed.opacity(0.65) :
                    isPreview ? BroadcastColors.previewGreen.opacity(0.55) :
                    BroadcastColors.borderSubtle,
                    lineWidth: 1
                )
        )
    }
}

// Compact Grid Card (Responsive)
public struct InputCardView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    public var onOpenSettings: () -> Void
    public var onDelete: () -> Void
    
    private var isProgram: Bool {
        appState.programInputIndex == input.channelIndex
    }
    
    private var isPreview: Bool {
        appState.previewInputIndex == input.channelIndex
    }
    
    private var tallyState: TallyState {
        if isProgram { return .program }
        if isPreview { return .preview }
        return .off
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                Text("\(input.channelIndex)")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(tallyState != .off ? tallyState.color : Color.black.opacity(0.85))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(3)
                
                HStack {
                    Spacer()
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                            .padding(2)
                            .background(Color.black.opacity(0.7))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: onDelete) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(2)
                            .background(Color.black.opacity(0.7))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(3)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isProgram ? BroadcastColors.programRed : (isPreview ? BroadcastColors.previewGreen : BroadcastColors.borderMedium), lineWidth: 1.5)
            )
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                if appState.doubleClickSendsToLive {
                    appState.selectProgramInput(input.channelIndex)
                } else {
                    appState.selectPreviewInput(input.channelIndex)
                }
            }
            .simultaneousGesture(
                TapGesture(count: 1).onEnded {
                    appState.selectPreviewInput(input.channelIndex)
                }
            )
            .help("Click to Preview • Double-click for Program (Live)")
            
            HStack {
                Text(input.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                
                // Mini 4-segment audio LED indicator in compact mode
                let lvl = Float(max(0, min(1, input.audioLevel)))
                HStack(spacing: 1) {
                    ForEach(0..<4, id: \.self) { i in
                        let thresh = Float(i + 1) / 4.0
                        Rectangle()
                            .fill(lvl >= thresh ? (i >= 3 ? BroadcastColors.vuRed : BroadcastColors.vuGreen) : Color.white.opacity(0.06))
                            .frame(width: 3.5, height: 4)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 1.5)
                .background(Color.black.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 2))
                
                if tallyState != .off {
                    Text(tallyState.label)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 1)
                        .background(tallyState.color)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(5)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(
                    isProgram ? BroadcastColors.programRed.opacity(0.7) :
                    (isPreview ? BroadcastColors.previewGreen.opacity(0.7) : BroadcastColors.borderSubtle),
                    lineWidth: 1
                )
        )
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
