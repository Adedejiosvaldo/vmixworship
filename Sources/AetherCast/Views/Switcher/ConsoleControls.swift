import SwiftUI

// The Switcher's controls: compact and solid like Apple's pro apps. Flat fills,
// continuous corners, SF Symbols, hover and press states; colour only means a state.

enum Console {
    static let radius: CGFloat = 6

    /// Legend colour that reads on a lit key or strip: white on red, black on green or amber.
    static func legend(on color: Color) -> Color {
        color == BroadcastColors.programRed ? .white : .black
    }
}

/// Compact button: neutral at rest, solid colour when its state is on.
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
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Console.radius, style: .continuous)
            configuration.label
                .font(.system(size: style.fontSize, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(style.lit.map(Console.legend(on:)) ?? BroadcastColors.textPrimary)
                .padding(.horizontal, style.fillsWidth ? 4 : 9)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .background(shape.fill(style.lit ?? BroadcastColors.cardBg))
                .overlay(shape.fill(BroadcastColors.textPrimary
                    .opacity(configuration.isPressed ? 0.18 : (isHovered && isEnabled ? 0.07 : 0)))
                    .allowsHitTesting(false))
                .overlay(shape.strokeBorder(BroadcastColors.borderMedium, lineWidth: 1))
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}

/// Small solid label: Preview, Program, Live, PiP.
struct TallyTag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Console.legend(on: color))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color))
            .fixedSize()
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
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(BroadcastColors.textPrimary)
                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(BroadcastColors.panelBg)
            Rectangle().fill(BroadcastColors.borderMedium).frame(height: 1)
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

/// The same meter standing up, for beside the transition fader.
struct ConsoleVerticalMeter: View {
    let level: Float
    private let steps = 20

    var body: some View {
        VStack(spacing: 2) {
            ForEach((0..<steps).reversed(), id: \.self) { step in
                let isLit = level * Float(steps) > Float(step)
                Rectangle().fill(!isLit ? BroadcastColors.track
                    : step >= 18 ? BroadcastColors.vuRed : (step >= 14 ? BroadcastColors.vuYellow : BroadcastColors.vuGreen))
            }
        }
        .frame(width: 6)
        .accessibilityHidden(true)
    }
}

/// Volume fader with a mark at 100%. Only the cap drags, so a stray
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
