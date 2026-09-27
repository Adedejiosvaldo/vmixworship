import SwiftUI

public struct TBarSlider: View {
    @Binding public var progress: Double // 0.0 to 1.0
    public var onComplete: () -> Void
    
    public init(progress: Binding<Double>, onComplete: @escaping () -> Void) {
        self._progress = progress
        self.onComplete = onComplete
    }
    
    public var body: some View {
        GeometryReader { geo in
            let totalHeight = geo.size.height
            let handleY = CGFloat(progress) * (totalHeight - 32)
            
            ZStack(alignment: .top) {
                // T-Bar Track
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.black.opacity(0.8))
                    .frame(width: 8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )
                
                // Track center tick
                Rectangle()
                    .fill(Color.white.opacity(0.3))
                    .frame(width: 14, height: 1)
                    .position(x: geo.size.width / 2, y: totalHeight / 2)
                
                // T-Bar Handle
                VStack(spacing: 0) {
                    HStack(spacing: 2) {
                        Rectangle().fill(Color.white.opacity(0.4)).frame(width: 2, height: 16)
                        Rectangle().fill(Color.white.opacity(0.8)).frame(width: 2, height: 16)
                        Rectangle().fill(Color.white.opacity(0.4)).frame(width: 2, height: 16)
                    }
                    .frame(width: 44, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(
                                LinearGradient(
                                    colors: [Color(white: 0.35), Color(white: 0.18)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(
                                progress > 0.0 ? BroadcastColors.cueCyan : Color.white.opacity(0.4),
                                lineWidth: progress > 0.0 ? 1.5 : 1
                            )
                    )
                    .shadow(color: Color.black.opacity(0.6), radius: 4, y: 2)
                }
                .offset(y: handleY)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let raw = value.location.y / (totalHeight - 32)
                            self.progress = max(0.0, min(1.0, Double(raw)))
                        }
                        .onEnded { _ in
                            if self.progress >= 0.95 {
                                self.progress = 1.0
                                self.onComplete()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    self.progress = 0.0
                                }
                            } else if self.progress <= 0.05 {
                                self.progress = 0.0
                            }
                        }
                )
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: 50)
    }
}
