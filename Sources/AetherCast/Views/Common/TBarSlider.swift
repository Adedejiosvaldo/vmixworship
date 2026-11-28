import SwiftUI

/// Minimalist flat T-Bar transition fader — matches OpenCode's restrained dark UI.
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
            let handleHeight: CGFloat = 18
            let travelDistance = max(1, totalHeight - handleHeight)
            let handleY = CGFloat(progress) * travelDistance

            ZStack(alignment: .top) {
                // Center 50% registration tick
                Rectangle()
                    .fill(BroadcastColors.borderMedium)
                    .frame(width: 24, height: 1)
                    .offset(y: totalHeight / 2)

                // Recessed Vertical Track
                Capsule()
                    .fill(BroadcastColors.canvasBg)
                    .frame(width: 6)
                    .overlay(
                        Capsule()
                            .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                    )

                // Active Fill Track
                if progress > 0.005 {
                    Capsule()
                        .fill(BroadcastColors.textSecondary)
                        .frame(width: 4, height: max(4, handleY + handleHeight / 2))
                        .padding(.top, 1)
                }

                // Minimalist Flat Handle
                RoundedRectangle(cornerRadius: 4)
                    .fill(progress > 0.0 ? BroadcastColors.primaryActionBg : BroadcastColors.cardHover)
                    .frame(width: 48, height: handleHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .fill(progress > 0.0 ? BroadcastColors.primaryActionFg.opacity(0.45) : BroadcastColors.textSecondary)
                            .frame(width: 18, height: 1.5)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(BroadcastColors.borderBright, lineWidth: 1)
                    )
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 64)
    }
}
