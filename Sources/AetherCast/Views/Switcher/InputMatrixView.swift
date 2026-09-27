import SwiftUI

public struct InputMatrixView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header bar
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "square.grid.3x3.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("INPUT MATRIX")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                
                Spacer()
                
                Text("\(appState.inputs.count) SOURCES")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(BroadcastColors.textMuted)
                
                // Load Video File button
                Button(action: {
                    loadCustomVideoFile()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "film.fill")
                        Text("Load Video File...")
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(BroadcastColors.cardBg)
                    .foregroundColor(BroadcastColors.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            
            // Grid of Input Cards
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(appState.inputs) { input in
                        InputCardView(input: input, appState: appState)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(10)
        .studioCard()
    }
    
    private func loadCustomVideoFile() {
        if let url = VideoPlayerEngine.shared.pickVideoFile() {
            let newIndex = appState.inputs.count + 1
            let name = url.deletingPathExtension().lastPathComponent
            let newInput = VideoInput(
                channelIndex: newIndex,
                name: name,
                type: .videoFile,
                resolution: CGSize(width: 1920, height: 1080),
                fps: 60.0,
                fileURL: url
            )
            appState.inputs.append(newInput)
            appState.selectPreviewInput(newIndex)
        }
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
        VStack(alignment: .leading, spacing: 5) {
            // Live thumbnail screen
            ZStack(alignment: .topLeading) {
                Color.black
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                // Channel index badge (1-8)
                Text("\(input.channelIndex)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(tallyState != .off ? tallyState.color : Color.black.opacity(0.85))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .padding(4)
                
                // Tally pill top-right
                HStack {
                    Spacer()
                    if tallyState != .off {
                        Text(tallyState.label)
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(tallyState.color)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                            .padding(4)
                    }
                }
            }
            .frame(width: 156, height: 88)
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
            
            // Name & Type
            HStack {
                Image(systemName: input.type.iconName)
                    .font(.system(size: 9))
                    .foregroundColor(BroadcastColors.textMuted)
                Text(input.name)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            
            // Action Buttons (PRV / PGM)
            HStack(spacing: 4) {
                Button(action: {
                    appState.selectPreviewInput(input.channelIndex)
                }) {
                    Text("PRV")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .background(isPreview ? BroadcastColors.previewGreen : BroadcastColors.cardBg)
                        .foregroundColor(isPreview ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    appState.selectProgramInput(input.channelIndex)
                }) {
                    Text("PGM")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 18)
                        .background(isProgram ? BroadcastColors.programRed : BroadcastColors.cardBg)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 156)
        .padding(6)
        .background(BroadcastColors.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
        )
    }
}
