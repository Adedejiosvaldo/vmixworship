import SwiftUI

public struct DSKOverlayBar: View {
    @ObservedObject public var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        HStack(spacing: 12) {
            // Overlays Label
            HStack(spacing: 5) {
                Image(systemName: "square.3.layers.3d.down.right")
                    .foregroundColor(BroadcastColors.overlayAmber)
                Text("OVERLAYS")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
            }
            
            // DSK 1 - 4 Buttons
            HStack(spacing: 8) {
                ForEach(appState.overlays) { overlay in
                    Button(action: {
                        appState.toggleOverlay(overlay.id)
                    }) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(overlay.isActive ? BroadcastColors.overlayAmber : Color.white.opacity(0.2))
                                .frame(width: 8, height: 8)
                                .shadow(color: overlay.isActive ? BroadcastColors.overlayAmber : .clear, radius: 4)
                            
                            VStack(alignment: .leading, spacing: 1) {
                                Text("DSK \(overlay.id)")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundColor(overlay.isActive ? .white : BroadcastColors.textSecondary)
                                Text(overlay.placement.rawValue)
                                    .font(.system(size: 8))
                                    .foregroundColor(overlay.isActive ? BroadcastColors.overlayAmber : BroadcastColors.textMuted)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(overlay.isActive ? BroadcastColors.overlayAmber.opacity(0.2) : BroadcastColors.cardBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(overlay.isActive ? BroadcastColors.overlayAmber : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            
            // Clear All DSK Panic Button
            Button(action: {
                appState.clearAllOverlays()
            }) {
                Text("CLEAR ALL DSK")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.6))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            
            Spacer()
            
            // EasyWorship Stage / Presentation Modifiers
            HStack(spacing: 8) {
                // Projection Mode Picker
                Menu {
                    ForEach(PresentationProjectionMode.allCases) { mode in
                        Button(action: {
                            appState.fusion.projectionMode = mode
                        }) {
                            HStack {
                                Text(mode.rawValue)
                                if appState.fusion.projectionMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(appState.fusion.projectionMode.badgeColor)
                            .frame(width: 7, height: 7)
                        Text(appState.fusion.projectionMode.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BroadcastColors.cardBg)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                }
                .menuStyle(.borderlessButton)
                
                // CLEAR TEXT Button
                Button(action: {
                    appState.fusion.isTextCleared.toggle()
                }) {
                    Text("CLEAR TEXT")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(appState.fusion.isTextCleared ? BroadcastColors.overlayAmber : BroadcastColors.cardBg)
                        .foregroundColor(appState.fusion.isTextCleared ? .black : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(appState.fusion.isTextCleared ? BroadcastColors.overlayAmber : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                
                // BLACKOUT Button
                Button(action: {
                    appState.fusion.isBlackout.toggle()
                }) {
                    Text("BLACKOUT")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(appState.fusion.isBlackout ? BroadcastColors.programRed : Color.black.opacity(0.8))
                        .foregroundColor(appState.fusion.isBlackout ? .white : BroadcastColors.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(appState.fusion.isBlackout ? BroadcastColors.programRed : BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .studioCard()
    }
}
