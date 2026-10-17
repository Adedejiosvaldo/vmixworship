import SwiftUI

/// Professional Broadcast Physical T-Bar Transition Fader
/// Modeled after the machined aluminum fader bars found on Blackmagic ATEM Constellation and Grass Valley consoles.
public struct TBarSlider: View {
    @Binding public var progress: Double // 0.0 to 1.0
    public var onComplete: () -> Void
    
    public init(progress: Binding<Double>, onComplete: @escaping () -> Void) {
        self._progress = progress
        self.onComplete = onComplete
    }
    
    private let ledSegments = 10
    
    public var body: some View {
        GeometryReader { geo in
            let totalHeight = geo.size.height
            let handleHeight: CGFloat = 28
            let travelDistance = max(1, totalHeight - handleHeight)
            let handleY = CGFloat(progress) * travelDistance
            
            HStack(spacing: 5) {
                // 1. Left Calibration Scale (0% to 100% with graduation ticks)
                VStack(alignment: .trailing, spacing: 0) {
                    calibrationTick(label: "100", isMajor: true)
                    Spacer()
                    calibrationTick(label: "75", isMajor: false)
                    Spacer()
                    calibrationTick(label: "50", isMajor: true)
                    Spacer()
                    calibrationTick(label: "25", isMajor: false)
                    Spacer()
                    calibrationTick(label: "0", isMajor: true)
                }
                .frame(width: 20)
                .padding(.vertical, handleHeight / 2)
                
                // 2. Milled Aluminum Track & Handle Assembly
                ZStack(alignment: .top) {
                    // Deep milled slot
                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.05, green: 0.055, blue: 0.065), Color(red: 0.08, green: 0.085, blue: 0.095)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.8), radius: 2, x: 1, y: 1)
                    
                    // Dual internal guide rails
                    HStack(spacing: 4) {
                        Rectangle()
                            .fill(LinearGradient(colors: [Color(white: 0.4), Color(white: 0.2)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 1.5)
                        Rectangle()
                            .fill(LinearGradient(colors: [Color(white: 0.4), Color(white: 0.2)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 1.5)
                    }
                    .padding(.vertical, 4)
                    
                    // Center 50% mix registration mark
                    Rectangle()
                        .fill(BroadcastColors.accent.opacity(0.6))
                        .frame(width: 18, height: 1.5)
                        .position(x: 23, y: totalHeight / 2)
                    
                    // Machined Aluminum T-Bar Handle
                    knurledTBarHandle
                        .offset(y: handleY)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let raw = value.location.y / travelDistance
                                    self.progress = max(0.0, min(1.0, Double(raw)))
                                }
                                .onEnded { _ in
                                    if self.progress >= 0.94 {
                                        self.progress = 1.0
                                        self.onComplete()
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                            withAnimation(.easeOut(duration: 0.15)) {
                                                self.progress = 0.0
                                            }
                                        }
                                    } else if self.progress <= 0.06 {
                                        withAnimation(.easeOut(duration: 0.1)) {
                                            self.progress = 0.0
                                        }
                                    }
                                }
                        )
                }
                .frame(width: 46)
                
                // 3. Right Vertical 10-Segment Transition LED Ladder
                VStack(spacing: 2) {
                    ForEach(0..<ledSegments, id: \.self) { i in
                        let segmentThreshold = Double(i + 1) / Double(ledSegments)
                        let isLit = progress >= segmentThreshold || (progress >= 0.98)
                        
                        RoundedRectangle(cornerRadius: 1)
                            .fill(
                                isLit ?
                                    (i >= 8 ? BroadcastColors.programRed : BroadcastColors.overlayAmber) :
                                    Color.white.opacity(0.06)
                            )
                            .frame(width: 5, height: 4)
                            .shadow(
                                color: isLit ? (i >= 8 ? BroadcastColors.programRed : BroadcastColors.overlayAmber).opacity(0.8) : Color.clear,
                                radius: isLit ? 3 : 0
                            )
                    }
                }
                .padding(.vertical, handleHeight / 2)
                .frame(width: 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 82)
    }
    
    // MARK: - Subcomponents
    
    private func calibrationTick(label: String, isMajor: Bool) -> some View {
        HStack(spacing: 2) {
            Text(label)
                .monospacedDigit()
                .font(.system(size: 7.5, weight: isMajor ? .bold : .medium))
                .foregroundColor(isMajor ? BroadcastColors.textSecondary : BroadcastColors.textMuted)
            Rectangle()
                .fill(isMajor ? Color.white.opacity(0.35) : Color.white.opacity(0.18))
                .frame(width: isMajor ? 5 : 3, height: 1)
        }
    }
    
    private var knurledTBarHandle: some View {
        ZStack {
            // Main chamfered block
            RoundedRectangle(cornerRadius: 4.5)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.40),
                            Color(white: 0.22),
                            Color(white: 0.15)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 46, height: 26)
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.6), Color.black.opacity(0.6)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(0.7), radius: 5, y: 3)
            
            // Knurled grip ribs (3 milled horizontal slots)
            VStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.black.opacity(0.55))
                        .frame(width: 24, height: 1.2)
                        .overlay(
                            Rectangle()
                                .fill(Color.white.opacity(0.2))
                                .frame(height: 0.5),
                            alignment: .bottom
                        )
                }
            }
            
            // Illuminated Center Registration Line (Active Amber Glow when in transition)
            Rectangle()
                .fill(
                    progress > 0.0 ?
                        BroadcastColors.overlayAmber :
                        Color.white.opacity(0.4)
                )
                .frame(width: 32, height: 1.5)
                .shadow(
                    color: progress > 0.0 ? BroadcastColors.overlayAmber.opacity(0.9) : Color.clear,
                    radius: 3
                )
        }
    }
}

