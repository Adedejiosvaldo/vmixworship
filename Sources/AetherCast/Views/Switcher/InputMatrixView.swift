import SwiftUI

public enum InputLayoutMode: String, CaseIterable, Identifiable {
    case vertical = "vMix Strips"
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
    private let categories = ["All", "Cameras", "Media", "Titles", "Worship"]
    
    private var filteredInputs: [VideoInput] {
        if selectedCategory == "All" { return appState.inputs }
        return appState.inputs.filter { input in
            switch selectedCategory {
            case "Cameras": return input.type == .camera || input.type == .screen
            case "Media": return input.type == .videoFile || input.type == .motionLoop || input.type == .colorBars || input.type == .solidColor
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
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header bar: Title, Category Pills, Layout options
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "slider.vertical.3")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("INPUTS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                
                // Category Filter Pills (All, Cameras, Media, Titles, Worship)
                HStack(spacing: 2) {
                    ForEach(categories, id: \.self) { cat in
                        Button(action: { selectedCategory = cat }) {
                            Text(cat)
                                .font(.system(size: 9, weight: selectedCategory == cat ? .bold : .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(selectedCategory == cat ? BroadcastColors.surfaceBg : Color.clear)
                                .foregroundColor(selectedCategory == cat ? .white : BroadcastColors.textMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                
                Spacer()
                
                // Inputs per row selector
                Menu {
                    Button("3 Inputs per Row") { inputsPerRow = 3 }
                    Button("4 Inputs per Row") { inputsPerRow = 4 }
                    Button("5 Inputs per Row") { inputsPerRow = 5 }
                    Button("6 Inputs per Row") { inputsPerRow = 6 }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "square.split.3x1.fill")
                            .font(.system(size: 8))
                        Text("\(inputsPerRow) / Row")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(BroadcastColors.surfaceBg)
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                
                // Layout Toggle (Vertical Strips vs Grid)
                HStack(spacing: 2) {
                    Button(action: { layoutMode = .vertical }) {
                        HStack(spacing: 3) {
                            Image(systemName: "rectangle.portrait.split.2x1")
                            Text("Strips")
                        }
                        .font(.system(size: 9, weight: layoutMode == .vertical ? .bold : .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(layoutMode == .vertical ? BroadcastColors.surfaceBg : Color.clear)
                        .foregroundColor(layoutMode == .vertical ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { layoutMode = .grid }) {
                        HStack(spacing: 3) {
                            Image(systemName: "square.grid.2x2")
                            Text("Grid")
                        }
                        .font(.system(size: 9, weight: layoutMode == .grid ? .bold : .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(layoutMode == .grid ? BroadcastColors.surfaceBg : Color.clear)
                        .foregroundColor(layoutMode == .grid ? .white : BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                }
                .padding(2)
                .background(BroadcastColors.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
            }
            .padding(.horizontal, 4)
            
            if appState.inputs.isEmpty {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.system(size: 38))
                        .foregroundColor(BroadcastColors.textMuted.opacity(0.8))
                    
                    VStack(spacing: 4) {
                        Text("No Video or Presentation Inputs")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(BroadcastColors.textPrimary)
                        Text("Add live cameras, video files, screens, or worship slides.\nYour setup will auto-save automatically.")
                            .font(.system(size: 11))
                            .foregroundColor(BroadcastColors.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    
                    HStack(spacing: 10) {
                        Button(action: {
                            isAddInputSheetOpen = true
                        }) {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                Text("Add Input")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(BroadcastColors.cardHover)
                            .foregroundColor(BroadcastColors.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(BroadcastColors.borderBright, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        
                        Button(action: {
                            appState.loadDemoSetup()
                        }) {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                Text("Load Church Template")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(BroadcastColors.cardBg)
                            .foregroundColor(BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Multi-Row Wrapping Input Grid
                let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: max(1, inputsPerRow))
                
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVGrid(columns: gridColumns, spacing: 8) {
                        ForEach(filteredInputs) { input in
                            if layoutMode == .vertical {
                                VMixVerticalStripView(
                                    input: input,
                                    appState: appState,
                                    onOpenSettings: {
                                        inspectingInputId = input.id
                                    },
                                    onDelete: {
                                        appState.removeInput(id: input.id)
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
                                        appState.removeInput(id: input.id)
                                    }
                                )
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.trailing, 2)
                }
                .frame(maxHeight: .infinity)
                
                // vMix Bottom Hardware Dock
                HStack(spacing: 8) {
                    Button(action: { isAddInputSheetOpen = true }) {
                        HStack(spacing: 4) {
                            Image(systemName: "plus.circle.fill")
                            Text("Add Input")
                        }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(BroadcastColors.cardHover)
                        .foregroundColor(BroadcastColors.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderBright, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { appState.broadcast.toggleRecording() }) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(appState.broadcast.isRecording ? BroadcastColors.programRed : Color.white.opacity(0.3))
                                .frame(width: 6, height: 6)
                            Text(appState.broadcast.isRecording ? "REC \(appState.broadcast.telemetry.formattedRecordTime)" : "Record")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(appState.broadcast.isRecording ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(appState.broadcast.isRecording ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { OutputRoutingManager.shared.toggleVirtualCamera() }) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(OutputRoutingManager.shared.isVirtualCameraActive ? BroadcastColors.previewGreen : Color.white.opacity(0.3))
                                .frame(width: 5, height: 5)
                            Text("External")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(BroadcastColors.borderMedium, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { appState.broadcast.toggleStreaming() }) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(appState.broadcast.isStreaming ? BroadcastColors.programRed : Color.white.opacity(0.3))
                                .frame(width: 6, height: 6)
                            Text(appState.broadcast.isStreaming ? "LIVE" : "Stream")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(appState.broadcast.isStreaming ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    
                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        .padding(10)
        .studioCard()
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
    }
}

// vMix-Style Vertical Channel Strip View (Responsive to Grid width)
public struct VMixVerticalStripView: View {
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
        VStack(alignment: .leading, spacing: 5) {
            // Strip Header: Channel Index, Name, Settings Gear, Close X
            HStack(spacing: 4) {
                Text("\(input.channelIndex)")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .frame(width: 16, height: 16)
                    .background(tallyState != .off ? tallyState.color : BroadcastColors.cardBg)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                
                Image(systemName: input.type.iconName)
                    .font(.system(size: 8))
                    .foregroundColor(BroadcastColors.textMuted)
                
                Text(input.name)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                
                Spacer()
                
                // Settings Gear Icon
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 8))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(2)
                }
                .buttonStyle(.plain)
                .help("Configure Input Settings")
                
                // Delete Input (X)
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(2)
                }
                .buttonStyle(.plain)
                .help("Remove Input from Studio")
            }
            
            // 16:9 Live Thumbnail Screen with glowing Tally Border (Click for PRV, Double-click for PGM)
            ZStack(alignment: .topTrailing) {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                // Live Tally Badge
                if tallyState != .off {
                    Text(tallyState.label)
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(tallyState.color)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                        .padding(3)
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(
                        isProgram ? BroadcastColors.programRed :
                        isPreview ? BroadcastColors.previewGreen :
                        BroadcastColors.borderMedium,
                        lineWidth: isProgram || isPreview ? 2 : 1
                    )
            )
            .shadow(
                color: isProgram ? BroadcastColors.programRed.opacity(0.4) :
                       isPreview ? BroadcastColors.previewGreen.opacity(0.4) : Color.clear,
                radius: 4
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
            
            // Audio Indicator Bar & Status
            HStack(spacing: 4) {
                // Mini LED VU Level Bar
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(BroadcastColors.surfaceBg)
                        .frame(height: 4)
                    
                    RoundedRectangle(cornerRadius: 1)
                        .fill(isProgram ? BroadcastColors.previewGreen : BroadcastColors.textMuted)
                        .frame(width: isProgram ? 50 : (isPreview ? 30 : 8), height: 4)
                }
                
                Spacer()
                
                if input.audioFollowVideo {
                    Text("AFV")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
                
                if input.isLooping && input.type == .videoFile {
                    Image(systemName: "repeat")
                        .font(.system(size: 7))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
            
            // vMix Channel Quick Action Bar: 1 2 3 4 Overlays + Cut
            HStack(spacing: 2) {
                ForEach(1...4, id: \.self) { dskNum in
                    let isOverlayActive = appState.overlays.first(where: { $0.id == dskNum })?.isActive == true
                    Button(action: {
                        appState.toggleOverlay(dskNum)
                    }) {
                        Text("\(dskNum)")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .frame(width: 14, height: 14)
                            .background(isOverlayActive ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                            .foregroundColor(isOverlayActive ? .black : BroadcastColors.textSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .buttonStyle(.plain)
                    .help("Toggle DSK Overlay \(dskNum)")
                }
                
                Spacer()
                
                Button(action: {
                    appState.selectProgramInput(input.channelIndex)
                }) {
                    Text("Cut")
                        .font(.system(size: 7, weight: .bold))
                        .padding(.horizontal, 4)
                        .frame(height: 14)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(6)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(
                    isProgram ? BroadcastColors.programRed.opacity(0.8) :
                    isPreview ? BroadcastColors.previewGreen.opacity(0.8) :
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
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(tallyState != .off ? tallyState.color : Color.black.opacity(0.85))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .padding(3)
                
                HStack {
                    Spacer()
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.white)
                            .padding(2)
                            .background(Color.black.opacity(0.7))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: onDelete) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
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
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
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
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                Spacer()
                if tallyState != .off {
                    Text(tallyState.label)
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(tallyState.color)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(5)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}
