import SwiftUI

public enum InputLayoutMode: String, CaseIterable, Identifiable {
    case vertical = "Vertical Strips (vMix)"
    case grid = "Compact Grid"
    
    public var id: String { rawValue }
}

public struct InputMatrixView: View {
    @ObservedObject public var appState: AppState
    @State private var layoutMode: InputLayoutMode = .vertical
    @State private var isAddInputSheetOpen: Bool = false
    @State private var inspectingInputId: UUID?
    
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
        VStack(alignment: .leading, spacing: 8) {
            // Header bar
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "slider.vertical.3")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("INPUT MATRIX")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                
                Text("\(appState.inputs.count) CHANNELS")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                
                Spacer()
                
                // Layout Toggle (Vertical Strips vs Grid)
                HStack(spacing: 2) {
                    Button(action: { layoutMode = .vertical }) {
                        HStack(spacing: 3) {
                            Image(systemName: "rectangle.portrait.split.2x1")
                            Text("vMix Strips")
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
                
                // Famous vMix-style "+ Add Input" button
                Button(action: {
                    isAddInputSheetOpen = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill")
                        Text("Add Input")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(red: 0.12, green: 0.28, blue: 0.45))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.cueCyan.opacity(0.8), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            
            // Channel Strips View
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(appState.inputs) { input in
                        if layoutMode == .vertical {
                            VMixVerticalStripView(
                                input: input,
                                appState: appState,
                                onOpenSettings: {
                                    inspectingInputId = input.id
                                }
                            )
                        } else {
                            InputCardView(
                                input: input,
                                appState: appState,
                                onOpenSettings: {
                                    inspectingInputId = input.id
                                }
                            )
                        }
                    }
                }
                .padding(.vertical, 2)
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

// vMix-Style Vertical Channel Strip View
public struct VMixVerticalStripView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    public var onOpenSettings: () -> Void
    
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
            // Strip Header: Channel Index, Name, Settings Gear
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
                        .font(.system(size: 9))
                        .foregroundColor(BroadcastColors.textMuted)
                        .padding(2)
                }
                .buttonStyle(.plain)
                .help("Configure Input Settings")
            }
            
            // 16:9 Live Thumbnail Screen with glowing Tally Border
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
            .frame(width: 144, height: 81)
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
            
            // Action Buttons: PRV (Green), PGM (Red), CUT
            HStack(spacing: 3) {
                Button(action: {
                    appState.selectPreviewInput(input.channelIndex)
                }) {
                    Text("PRV")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(isPreview ? BroadcastColors.previewGreen : BroadcastColors.cardBg)
                        .foregroundColor(isPreview ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(isPreview ? BroadcastColors.previewGreen : BroadcastColors.borderMedium, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    appState.selectProgramInput(input.channelIndex)
                }) {
                    Text("PGM")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(isProgram ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(isProgram ? BroadcastColors.programRed : BroadcastColors.borderMedium, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    appState.selectPreviewInput(input.channelIndex)
                    appState.performCut()
                }) {
                    Text("CUT")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .frame(minHeight: 20)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            
            // Audio Indicator Bar & Status
            HStack(spacing: 4) {
                // Mini LED VU Level Bar
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(BroadcastColors.surfaceBg)
                        .frame(height: 4)
                    
                    RoundedRectangle(cornerRadius: 1)
                        .fill(isProgram ? BroadcastColors.previewGreen : BroadcastColors.textMuted)
                        .frame(width: isProgram ? 60 : (isPreview ? 35 : 10), height: 4)
                }
                
                Spacer()
                
                if input.audioFollowVideo {
                    Text("AFV")
                        .font(.system(size: 7, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.cueCyan)
                }
                
                if input.isLooping && input.type == .videoFile {
                    Image(systemName: "repeat")
                        .font(.system(size: 7))
                        .foregroundColor(BroadcastColors.textMuted)
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
        }
        .frame(width: 144)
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

// Compact Grid Card
public struct InputCardView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    public var onOpenSettings: () -> Void
    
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
                            .font(.system(size: 9))
                            .foregroundColor(.white)
                            .padding(3)
                            .background(Color.black.opacity(0.7))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(3)
                }
            }
            .frame(width: 120, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(isProgram ? BroadcastColors.programRed : (isPreview ? BroadcastColors.previewGreen : BroadcastColors.borderMedium), lineWidth: 1.5)
            )
            
            HStack {
                Text(input.name)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            
            HStack(spacing: 2) {
                Button("PRV") { appState.selectPreviewInput(input.channelIndex) }
                    .font(.system(size: 8, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 16)
                    .background(isPreview ? BroadcastColors.previewGreen : BroadcastColors.cardBg)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .buttonStyle(.plain)
                
                Button("PGM") { appState.selectProgramInput(input.channelIndex) }
                    .font(.system(size: 8, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 16)
                    .background(isProgram ? BroadcastColors.programRed : BroadcastColors.cardBg)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .buttonStyle(.plain)
            }
        }
        .frame(width: 120)
        .padding(5)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}
