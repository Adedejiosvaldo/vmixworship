import SwiftUI

/// The desk's T-bar: a gripped handle in a slot, a 0–100 scale that matches its travel,
/// and a light ladder that follows the real transition (by hand or on Auto).
/// Only the handle drags, and it moves by how far you drag, so a stray click on the
/// slot can never jump the live picture.
public struct TBarSlider: View {
    @Binding public var progress: Double // 0.0 to 1.0
    public var onComplete: () -> Void
    @State private var dragStart: Double?
    @Environment(\.isEnabled) private var isEnabled

    private let handleHeight: CGFloat = 24
    private let lights = 10

    public init(progress: Binding<Double>, onComplete: @escaping () -> Void) {
        self._progress = progress
        self.onComplete = onComplete
    }

    public var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.height - handleHeight)
            HStack(spacing: 4) {
                scale(travel: travel)
                slot(travel: travel)
                ladder
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement()
        .accessibilityLabel("Manual transition")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }

    /// 0 at the top, where the handle rests; each mark lines up with the handle's centre.
    private func scale(travel: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            ForEach(0..<5, id: \.self) { mark in
                HStack(spacing: 3) {
                    if mark % 2 == 0 {
                        Text("\(mark * 25)")
                            .monospacedDigit()
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Console.textDim)
                            .fixedSize()
                    }
                    Rectangle().fill(Console.textDim).frame(width: mark % 2 == 0 ? 6 : 4, height: 1)
                }
                .frame(height: 14)
                .offset(y: handleHeight / 2 - 7 + travel * CGFloat(mark) / 4)
            }
        }
        .frame(width: 32, alignment: .trailing)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func slot(travel: CGFloat) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Console.groove)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Console.edge, lineWidth: 1))
                .frame(width: 12)

            RoundedRectangle(cornerRadius: Console.corner)
                .fill(Console.grip)
                .overlay {
                    VStack(spacing: 3) {
                        Rectangle().fill(Console.gripLine).frame(height: 1)
                        Rectangle().fill(progress > 0 ? Console.amber : Console.gripLine).frame(height: 2)
                        Rectangle().fill(Console.gripLine).frame(height: 1)
                    }
                    .padding(.horizontal, 8)
                }
                .frame(width: 52, height: handleHeight)
                .opacity(isEnabled ? 1 : 0.6)
                .contentShape(Rectangle())
                .offset(y: CGFloat(progress) * travel)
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
        .frame(width: 52)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var ladder: some View {
        VStack(spacing: 2) {
            ForEach(0..<lights, id: \.self) { light in
                Rectangle().fill(progress * Double(lights) > Double(light) ? Console.amber : Console.groove)
            }
        }
        .frame(width: 6)
        .padding(.vertical, handleHeight / 2)
    }
}
