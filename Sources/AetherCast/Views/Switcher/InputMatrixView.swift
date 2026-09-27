import SwiftUI

public struct InputMatrixView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header bar
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3.fill")
                        .foregroundColor(BroadcastColors.cueCyan)
                    Text("INPUT MATRIX")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                
                Spacer()
                
                Text("\(appState.inputs.count) SOURCES LOADED")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                
                // Add Source button
                Button(action: {
                    addNewInput()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill")
                        Text("Add Input")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.cueCyan)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.cueCyan.opacity(0.5), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            
            // Grid of Input Cards
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(appState.inputs) { input in
                        InputCardView(input: input, appState: appState)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding(12)
        .studioCard()
    }
    
    private func addNewInput() {
        let newIndex = appState.inputs.count + 1
        let newInput = VideoInput(
            channelIndex: newIndex,
            name: "NDI Feed \(newIndex)",
            type: .camera,
            resolution: CGSize(width: 1920, height: 1080),
            fps: 60.0
        )
        appState.inputs.append(newInput)
    }
}

public struct InputCardView: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    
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
            // Live thumbnail screen
            ZStack(alignment: .topLeading) {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                // Channel index badge (1-8)
                Text("\(input.channelIndex)")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tallyState != .off ? tallyState.color : Color.black.opacity(0.8))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(5)
                
                // Tally pill top-right
                HStack {
                    Spacer()
                    if tallyState != .off {
                        Text(tallyState.label)
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(tallyState.color)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .padding(5)
                    }
                }
            }
            .frame(width: 170, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(
                        isProgram ? BroadcastColors.programRed :
                        isPreview ? BroadcastColors.previewGreen :
                        BroadcastColors.borderMedium,
                        lineWidth: isProgram || isPreview ? 2.5 : 1
                    )
            )
            .shadow(
                color: isProgram ? BroadcastColors.programRed.opacity(0.4) :
                       isPreview ? BroadcastColors.previewGreen.opacity(0.4) :
                       Color.clear,
                radius: 5
            )
            
            // Name & Type
            HStack {
                Image(systemName: input.type.iconName)
                    .font(.system(size: 10))
                    .foregroundColor(BroadcastColors.cueCyan)
                Text(input.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer()
            }
            
            // Quick Action Buttons (PGM / PRV)
            HStack(spacing: 4) {
                Button(action: {
                    appState.selectPreviewInput(input.channelIndex)
                }) {
                    Text("PRV")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(isPreview ? BroadcastColors.previewGreen : BroadcastColors.cardBg)
                        .foregroundColor(isPreview ? .black : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(isPreview ? BroadcastColors.previewGreen : BroadcastColors.borderSubtle, lineWidth: 1)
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
                        .foregroundColor(isProgram ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(isProgram ? BroadcastColors.programRed : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 170)
        .padding(8)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}
