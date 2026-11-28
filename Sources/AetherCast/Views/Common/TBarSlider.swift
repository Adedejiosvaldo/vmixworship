import SwiftUI

/// Manual transition fader: drag left to right to bring Preview onto Program.
/// Only the handle drags, and it moves by how far you drag, so a stray click on
/// the track can never jump the live picture.
public struct TBarSlider: View {
    @Binding public var progress: Double // 0.0 to 1.0
    public var onComplete: () -> Void
    @State private var dragStart: Double?
    @Environment(\.isEnabled) private var isEnabled

    private let handleWidth: CGFloat = 18

    public init(progress: Binding<Double>, onComplete: @escaping () -> Void) {
        self._progress = progress
        self.onComplete = onComplete
    }

    public var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.width - handleWidth)
            let x = CGFloat(progress) * travel

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(BroadcastColors.track)
                    .frame(height: 4)
                Capsule()
                    .fill(BroadcastColors.programRed)
                    .frame(width: progress > 0 ? x + handleWidth / 2 : 0, height: 4)

                RoundedRectangle(cornerRadius: 5)
                    .fill(BroadcastColors.textPrimary)
                    .frame(width: handleWidth, height: 26)
                    .opacity(isEnabled ? 1 : 0.5)
                    .contentShape(Rectangle())
                    .offset(x: x)
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let start = dragStart ?? progress
                                dragStart = start
                                progress = max(0, min(1, start + Double(value.translation.width / travel)))
                            }
                            .onEnded { _ in
                                dragStart = nil
                                if progress >= 0.94 {
                                    onComplete()
                                    progress = 0
                                } else if progress <= 0.06 {
                                    withAnimation(.easeOut(duration: 0.1)) { progress = 0 }
                                }
                            }
                    )
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel("Manual transition")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}
