import SwiftUI

// The Switcher desk: AetherCast's original ATEM-style look. Matte slate plates on a
// darker ground, keycaps with one fine edge, solid colour only for a real state.
// No gradients, glow, blur or shadow.

enum Console {
    private static var isLight: Bool { AppTheme.current == .light }
    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    // Chassis
    static var ground: Color {
        switch AppTheme.current {
        case .dark: return rgb(0x060606)      // the owner's black, behind the plates
        case .sanctuary: return rgb(0x111214)
        case .light: return rgb(0xB9BCC2)
        }
    }
    static var panel: Color { isLight ? rgb(0xDFE1E5) : rgb(0x1C1D21) }
    static var well: Color { isLight ? rgb(0xC9CCD2) : rgb(0x131417) }
    static var key: Color { isLight ? rgb(0xF5F6F8) : rgb(0x2E3037) }
    static var keyHover: Color { isLight ? rgb(0xFFFFFF) : rgb(0x3A3D45) }
    /// Number badge of an input that is neither live nor in Preview.
    static var keyNumber: Color { rgb(0x4A4E58) }
    static var edge: Color { isLight ? Color.black.opacity(0.16) : Color.white.opacity(0.10) }

    // Legends
    static var text: Color { isLight ? rgb(0x17181B) : rgb(0xF2F2F2) }
    static var textDim: Color { isLight ? rgb(0x464A52) : rgb(0xB3B6BD) }
    static var grip: Color { isLight ? rgb(0x5A5E67) : rgb(0x8A8E98) }
    static var gripLine: Color { isLight ? rgb(0xDFE1E5) : rgb(0x1C1D21) }

    // State. Fills carry a legend; the line colours are for frames and text on the chassis.
    static let red = rgb(0xCF2323)            // Program, recording, streaming, muted
    static let green = rgb(0x157A3A)          // Preview
    static let amber = rgb(0xE08A1E)          // overlays, and a transition in progress
    static var selected: Color { isLight ? rgb(0x3A3D45) : rgb(0xD5D8DE) }
    static var redLine: Color { isLight ? rgb(0xB91C1C) : rgb(0xF0524F) }
    static var greenLine: Color { isLight ? rgb(0x157A3A) : rgb(0x35B765) }
    static var amberLine: Color { isLight ? rgb(0x8A4B00) : rgb(0xF0A03C) }

    static let corner: CGFloat = 4
    static let gap: CGFloat = 6

    static func legend(on color: Color) -> Color {
        if color == amber { return .black }
        if color == selected { return isLight ? .white : .black }
        return .white
    }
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
        @State private var isHovered = false

        var body: some View {
            let cap = RoundedRectangle(cornerRadius: Console.corner)
            configuration.label
                .font(.system(size: style.fontSize, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle((style.lit.map(Console.legend(on:)) ?? Console.text).opacity(isEnabled ? 1 : 0.45))
                .padding(.horizontal, style.fillsWidth || style.width != nil ? 2 : 8)
                .frame(width: style.width)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .background(cap.fill(style.lit ?? (isHovered && isEnabled ? Console.keyHover : Console.key))
                    .opacity(isEnabled ? 1 : 0.5))
                .overlay(cap.fill(Color.black.opacity(configuration.isPressed ? 0.3 : 0)).allowsHitTesting(false))
                .overlay(cap.strokeBorder(Console.edge, lineWidth: 1).allowsHitTesting(false))
                .contentShape(cap)
                .onHover { isHovered = $0 }
        }
    }
}

extension View {
    /// One chassis plate of the desk.
    func consolePlate() -> some View {
        background(RoundedRectangle(cornerRadius: 6).fill(Console.panel))
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// "1 PGM" / "2 PRV": the number and bus of a monitor or input.
struct TallyBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .monospacedDigit()
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(Console.legend(on: color))
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: Console.corner).fill(color))
            .fixedSize()
    }
}

/// A key legend with a chevron, for keys that open a menu.
struct MenuLegend: View {
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Text(title).monospacedDigit()
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
        }
    }
}

extension ButtonStyle where Self == ConsoleKeyStyle {
    static func consoleKey(lit: Color? = nil, height: CGFloat = 26, width: CGFloat? = nil,
                           fillsWidth: Bool = false, fontSize: CGFloat = 12) -> ConsoleKeyStyle {
        ConsoleKeyStyle(lit: lit, height: height, width: width, fillsWidth: fillsWidth, fontSize: fontSize)
    }
}

/// Plain section bar: a title, then its keys. Add a Spacer to push keys to the right.
struct SwitcherSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Console.text)
                .fixedSize()
                .padding(.trailing, 8)
            trailing()
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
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
                Rectangle().fill(level * Float(steps) > Float(step) ? color(step) : Console.well)
            }
        }
        .frame(width: isVertical ? 5 : nil, height: isVertical ? nil : 4)
        .accessibilityHidden(true)
    }

    private func color(_ step: Int) -> Color {
        step >= 22 ? Console.redLine : (step >= 17 ? Console.amberLine : Console.greenLine)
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
                RoundedRectangle(cornerRadius: 2).fill(Console.well).frame(width: 6)
                Rectangle().fill(Console.textDim).frame(width: 24, height: 1).offset(y: y(1) + cap / 2)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Console.grip)
                    .overlay(Rectangle().fill(Console.gripLine).frame(height: 2).padding(.horizontal, 3))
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
                Rectangle().fill(Console.well).frame(height: 6)
                Rectangle().fill(Console.grip).frame(width: geo.size.width * fraction, height: 6)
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
