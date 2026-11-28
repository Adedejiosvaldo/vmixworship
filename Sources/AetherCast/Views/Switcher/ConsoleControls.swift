import SwiftUI

// The Switcher is a hardware-style control panel: matte, square and flat.
// No gradients, glass, shadows or hover glow. A key has no outline; its fill is its
// shape, and a solid colour means it is on.

enum Console {
    static let red = Color(red: 0.78, green: 0.12, blue: 0.10)
    static let green = Color(red: 0.10, green: 0.50, blue: 0.18)
    static let yellow = Color(red: 0.90, green: 0.68, blue: 0.12)

    static var panel: Color { BroadcastColors.surfaceBg }
    static var key: Color { BroadcastColors.cardHover }

    static func legend(on color: Color) -> Color { color == yellow ? .black : .white }
}

struct ConsoleKeyStyle: ButtonStyle {
    var lit: Color? = nil
    var height: CGFloat = 26
    var width: CGFloat? = nil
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
            configuration.label
                .font(.system(size: style.fontSize, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(style.lit.map(Console.legend(on:)) ?? BroadcastColors.textPrimary)
                .padding(.horizontal, style.fillsWidth || style.width != nil ? 2 : 8)
                .frame(width: style.width)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .background(Rectangle().fill(style.lit ?? Console.key))
                .overlay(Color.black.opacity(configuration.isPressed ? 0.35 : 0).allowsHitTesting(false))
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
        }
    }
}

extension ButtonStyle where Self == ConsoleKeyStyle {
    static func consoleKey(lit: Color? = nil, height: CGFloat = 26, width: CGFloat? = nil,
                           fillsWidth: Bool = false, fontSize: CGFloat = 12) -> ConsoleKeyStyle {
        ConsoleKeyStyle(lit: lit, height: height, width: width, fillsWidth: fillsWidth, fontSize: fontSize)
    }
}

/// Plain section bar: a title and its keys.
struct SwitcherSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(Console.panel)
    }
}

/// Stepped level meter, across or upright.
struct ConsoleMeter: View {
    let level: Float
    var isVertical = false
    private let steps = 24

    var body: some View {
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: 1)) : AnyLayout(HStackLayout(spacing: 1))
        layout {
            ForEach(0..<steps, id: \.self) { index in
                let step = isVertical ? steps - 1 - index : index
                Rectangle().fill(level * Float(steps) > Float(step) ? color(step) : BroadcastColors.track)
            }
        }
        .frame(width: isVertical ? 5 : nil, height: isVertical ? nil : 4)
        .accessibilityHidden(true)
    }

    private func color(_ step: Int) -> Color {
        step >= 22 ? Console.red : (step >= 17 ? Console.yellow : Console.green)
    }
}

/// Upright volume fader with a line at 100%. Only the cap drags, so a stray click
/// never jumps the level. Double-click the cap for 100%.
struct ConsoleFader: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    @State private var dragStart: Double?

    private let cap: CGFloat = 18

    private func set(_ newValue: Double) {
        value = min(max(newValue, range.lowerBound), range.upperBound)
    }

    var body: some View {
        GeometryReader { geo in
            let span = range.upperBound - range.lowerBound
            let travel = max(1, geo.size.height - cap)
            let y = { (v: Double) in CGFloat((range.upperBound - v) / span) * travel }

            ZStack(alignment: .top) {
                Rectangle().fill(BroadcastColors.track).frame(width: 4)
                Rectangle().fill(BroadcastColors.textMuted).frame(width: 24, height: 1).offset(y: y(1) + cap / 2)
                Rectangle()
                    .fill(BroadcastColors.textSecondary)
                    .overlay(Rectangle().fill(BroadcastColors.canvasBg).frame(height: 2))
                    .frame(width: 26, height: cap)
                    .contentShape(Rectangle())
                    .offset(y: y(value))
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { drag in
                                let start = dragStart ?? value
                                dragStart = start
                                set(start - Double(drag.translation.height / travel) * span)
                            }
                            .onEnded { _ in dragStart = nil }
                    )
                    .simultaneousGesture(TapGesture(count: 2).onEnded { set(1) })
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: 28)
        .help("Drag to change. Double-click the handle for 100%.")
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { set(value + ($0 == .increment ? 0.05 : -0.05)) }
    }
}

/// Flat position bar for a video. Commits once, when the drag ends.
struct ConsoleScrubber: View {
    let position: Double
    let duration: Double
    @Binding var scrub: Double?
    let onCommit: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let fraction = duration > 0 ? min(1, max(0, (scrub ?? position) / duration)) : 0
            ZStack(alignment: .leading) {
                Rectangle().fill(BroadcastColors.track).frame(height: 6)
                Rectangle().fill(BroadcastColors.textSecondary).frame(width: geo.size.width * fraction, height: 6)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { scrub = duration * min(1, max(0, $0.location.x / max(1, geo.size.width))) }
                    .onEnded { _ in
                        if let target = scrub { onCommit(target) }
                        scrub = nil
                    }
            )
        }
        .frame(height: 22)
        .disabled(duration == 0)
        .accessibilityElement()
        .accessibilityLabel("Video position")
        .accessibilityAdjustableAction { onCommit(min(duration, max(0, position + ($0 == .increment ? 5 : -5)))) }
    }
}
