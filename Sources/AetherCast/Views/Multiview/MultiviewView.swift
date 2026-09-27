import SwiftUI

public struct MultiviewView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 8) {
            // TOP ROW: PREVIEW & PROGRAM
            HStack(spacing: 8) {
                // PREVIEW (Left)
                VStack(spacing: 4) {
                    HStack {
                        TallyBadge(state: .preview)
                        Text("PREVIEW")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.previewGreen)
                        Spacer()
                    }
                    
                    ZStack {
                        Color.black
                        if let prv = appState.previewInput {
                            InputRendererView(input: prv, appState: appState, isProgramBus: false)
                        }
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.previewGreen, lineWidth: 2)
                    )
                }
                
                // PROGRAM (Right)
                VStack(spacing: 4) {
                    HStack {
                        TallyBadge(state: .program)
                        Text("PROGRAM")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(BroadcastColors.programRed)
                        Spacer()
                    }
                    
                    ZStack {
                        Color.black
                        if let pgm = appState.programInput {
                            InputRendererView(input: pgm, appState: appState, isProgramBus: true)
                        }
                        
                        // Overlays
                        ForEach(appState.overlays) { overlay in
                            if overlay.isActive {
                                OverlayRenderLayer(overlay: overlay, appState: appState)
                            }
                        }
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.programRed, lineWidth: 2)
                    )
                }
            }
            .frame(maxHeight: .infinity)
            
            // BOTTOM 2 ROWS: 8 LIVE INPUTS
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(appState.inputs) { input in
                    MultiviewInputTile(input: input, appState: appState)
                }
            }
        }
        .padding(10)
        .background(Color.black.ignoresSafeArea())
    }
}

public struct MultiviewInputTile: View {
    public var input: VideoInput
    @ObservedObject public var appState: AppState
    
    private var isProgram: Bool { appState.programInputIndex == input.channelIndex }
    private var isPreview: Bool { appState.previewInputIndex == input.channelIndex }
    
    public var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .bottomLeading) {
                Color(white: 0.08)
                InputRendererView(input: input, appState: appState, isProgramBus: isProgram)
                
                // Label
                HStack(spacing: 4) {
                    Text("\(input.channelIndex):")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                    Text(input.name)
                        .font(.system(size: 9, weight: .bold))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    isProgram ? BroadcastColors.programRed :
                    isPreview ? BroadcastColors.previewGreen :
                    Color.black.opacity(0.75)
                )
                .foregroundColor(isProgram || isPreview ? .black : .white)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .padding(4)
            }
            .aspectRatio(16/9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(
                        isProgram ? BroadcastColors.programRed :
                        isPreview ? BroadcastColors.previewGreen :
                        BroadcastColors.borderSubtle,
                        lineWidth: isProgram || isPreview ? 2 : 1
                    )
            )
        }
    }
}
