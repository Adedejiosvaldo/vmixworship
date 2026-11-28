import SwiftUI

/// Manual transition fader: pull down to bring Preview onto Program.
/// Only the handle drags, and it moves by how far you drag, so a stray click on
/// the track can never jump the live picture.
public struct TBarSlider: View {
    @Binding public var progress: Double // 0.0 to 1.0
    public var onComplete: () -> Void
    @State private var dragStart: Double?
    @Environment(\.isEnabled) private var isEnabled

    private let handleHeight: CGFloat = 20

    public init(progress: Binding<Double>, onComplete: @escaping () -> Void) {
        self._progress = progress
        self.onComplete = onComplete
    }

    public var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.height - handleHeight)
            let y = CGFloat(progress) * travel

            ZStack(alignment: .top) {
                // Notches every quarter
                VStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { notch in
                        if notch > 0 { Spacer(minLength: 0) }
                        Rectangle()
                            .fill(BroadcastColors.borderBright)
                            .frame(width: notch % 2 == 0 ? 90 : 70, height: 1)
                    }
                }
                .padding(.vertical, handleHeight / 2)
                Rectangle()
                    .fill(BroadcastColors.canvasBg)
                    .frame(width: 8)
                    .overlay(Rectangle().stroke(BroadcastColors.borderBright, lineWidth: 1))
                Rectangle()
                    .fill(BroadcastColors.programRed)
                    .frame(width: 8, height: progress > 0 ? y + handleHeight / 2 : 0)

                RoundedRectangle(cornerRadius: 2)
                    .fill(BroadcastColors.textPrimary)
                    .overlay(Rectangle().fill(BroadcastColors.canvasBg).frame(height: 2).padding(.horizontal, 10))
                    .frame(width: 74, height: handleHeight)
                    .opacity(isEnabled ? 1 : 0.5)
                    .contentShape(Rectangle())
                    .offset(y: y)
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let start = dragStart ?? progress
                                dragStart = start
                                progress = max(0, min(1, start + Double(value.translation.height / travel)))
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
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement()
        .accessibilityLabel("Manual transition")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}
