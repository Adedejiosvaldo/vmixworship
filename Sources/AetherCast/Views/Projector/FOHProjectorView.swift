import SwiftUI

public struct FOHProjectorView: View {
    @ObservedObject public var appState: AppState
    @ObservedObject private var routing = OutputRoutingManager.shared
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            switch routing.fohSource {
            case .cleanSlides:
                // Traditional Church Sanctuary Projector (Clean full-screen lyrics & scripture)
                SlideRendererView(fusion: appState.fusion, isLowerThirdOnly: false)
                    .ignoresSafeArea()
                
            case .programBus:
                // Master Mixed Broadcast (Live video switcher feed + lower thirds)
                ZStack {
                    if let pgm = appState.programInput {
                        InputRendererView(input: pgm, appState: appState, isProgramBus: true)
                    }
                    
                    // Overlays
                    ForEach(appState.overlays) { overlay in
                        if overlay.isActive {
                            OverlayRenderLayer(overlay: overlay, appState: appState)
                        }
                    }
                    
                    if appState.isFTB {
                        Color.black
                    }
                }
                .aspectRatio(16/9, contentMode: .fit)
                .ignoresSafeArea()
                
            case .previewBus:
                // Cued Preview Standby
                if let prv = appState.previewInput {
                    InputRendererView(input: prv, appState: appState, isProgramBus: false)
                        .aspectRatio(16/9, contentMode: .fit)
                        .ignoresSafeArea()
                }
            }
        }
    }
}
