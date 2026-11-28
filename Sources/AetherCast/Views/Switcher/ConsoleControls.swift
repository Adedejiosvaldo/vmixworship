import SwiftUI

// The Switcher is a control desk, not a document: square, tight, flat, and lit
// only when something is on. These parts are for the Switcher tab only.

enum Console {
    static let radius: CGFloat = 3

    /// Legend colour that reads on a lit key or strip: white on red, black on green or amber.
    static func legend(on color: Color) -> Color {
        color == BroadcastColors.programRed ? .white : .black
    }
}

/// A desk key: hard edge, a lip it presses into, and a solid fill when lit.
struct ConsoleKeyStyle: ButtonStyle {
    var lit: Color? = nil
    var height: CGFloat = 28
    var fillsWidth = false
    var fontSize: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        KeyBody(configuration: configuration, style: self)
    }

    private struct KeyBody: View {
        let configuration: Configuration
        let style: ConsoleKeyStyle
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(.system(size: style.fontSize, weight: .bold))
                .lineLimit(1)
                .foregroundStyle(style.lit.map(Console.legend(on:)) ?? BroadcastColors.textPrimary)
                .padding(.horizontal, style.fillsWidth ? 4 : 10)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .offset(y: pressed ? 1 : -1)
                .background {
                    ZStack(alignment: .bottom) {
                        style.lit ?? (pressed ? BroadcastColors.cardBg : BroadcastColors.cardHover)
                        Color.black.opacity(pressed ? 0 : 0.35).frame(height: 3)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Console.radius))
                .overlay(RoundedRectangle(cornerRadius: Console.radius)
                    .stroke(BroadcastColors.borderBright, lineWidth: 1))
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
        }
    }
}

extension ButtonStyle where Self == ConsoleKeyStyle {
    static func consoleKey(lit: Color? = nil, height: CGFloat = 28, fillsWidth: Bool = false, fontSize: CGFloat = 12) -> ConsoleKeyStyle {
        ConsoleKeyStyle(lit: lit, height: height, fillsWidth: fillsWidth, fontSize: fontSize)
    }
}

/// Section legend with its keys on the right.
struct SwitcherSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .accessibilityLabel(title)
                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(BroadcastColors.surfaceBg)
            Rectangle().fill(BroadcastColors.borderBright).frame(height: 1)
        }
    }
}

/// Stepped level meter: green, amber near the top, red just before it distorts.
struct ConsoleMeter: View {
    let level: Float
    private let steps = 28

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<steps, id: \.self) { step in
                let isLit = level * Float(steps) > Float(step)
                Rectangle().fill(isLit ? color(step) : BroadcastColors.track)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private func color(_ step: Int) -> Color {
        step >= 25 ? BroadcastColors.vuRed : (step >= 20 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen)
    }
}

/// Square-capped volume fader with a mark at 100%. Only the cap drags, so a stray
/// click never jumps the level. Double-click the cap for 100%.
struct ConsoleFader: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    @State private var dragStart: Double?

    private let capWidth: CGFloat = 16

    private func fraction(_ value: Double) -> CGFloat {
        CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
    }

    private func set(_ newValue: Double) {
        value = min(max(newValue, range.lowerBound), range.upperBound)
    }

    var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.width - capWidth)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(BroadcastColors.track)
                    .frame(height: 4)
                Rectangle()
                    .fill(BroadcastColors.textMuted)
                    .frame(width: 1, height: 20)
                    .offset(x: fraction(1) * travel + capWidth / 2)
                RoundedRectangle(cornerRadius: 2)
                    .fill(BroadcastColors.textPrimary)
                    .overlay(Rectangle().fill(BroadcastColors.canvasBg).frame(width: 2, height: 14))
                    .frame(width: capWidth, height: 22)
                    .contentShape(Rectangle())
                    .offset(x: fraction(value) * travel)
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { drag in
                                let start = dragStart ?? value
                                dragStart = start
                                set(start + Double(drag.translation.width / travel) * (range.upperBound - range.lowerBound))
                            }
                            .onEnded { _ in dragStart = nil }
                    )
                    .simultaneousGesture(TapGesture(count: 2).onEnded { set(1) })
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 24)
        .help("Drag to change. Double-click the handle for 100%.")
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            set(value + (direction == .increment ? 0.05 : -0.05))
        }
    }
}
