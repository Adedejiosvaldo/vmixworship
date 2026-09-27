import SwiftUI

public struct FOHProjectorView: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            SlideRendererView(fusion: appState.fusion, isLowerThirdOnly: false)
                .ignoresSafeArea()
        }
    }
}
