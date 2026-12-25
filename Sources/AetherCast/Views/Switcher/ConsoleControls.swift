import SwiftUI

// The Switcher desk: AetherCast's original ATEM-style layout in the app theme's own
// surfaces, so it matches every other page. Matte plates, keycaps with one fine edge, solid colour only for a real state.
// No gradients, glow, blur or shadow.

enum Console {
    private static var isLight: Bool { AppTheme.current == .light }
    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    // Surfaces and legends come from the app theme. Black is the owner's #060606, with no blue.
    static var ground: Color { BroadcastColors.canvasBg }
    static var panel: Color { BroadcastColors.panelBg }
    /// Behind an input.
    static var well: Color { BroadcastColors.surfaceBg }
    /// Fader tracks and unlit lights: always visible on a plate.
    static var groove: Color { BroadcastColors.borderBright }
    static var key: Color { BroadcastColors.cardBg }
    static var keyHover: Color { BroadcastColors.cardHover }
    static var edge: Color { BroadcastColors.borderMedium }

    static var text: Color { BroadcastColors.textPrimary }
    static var textDim: Color { BroadcastColors.textSecondary }
    static var grip: Color { BroadcastColors.textMuted }
    static var gripLine: Color { BroadcastColors.panelBg }

    // State. Fills carry a legend; the line colours are for frames and text on the chassis.
    static let red = rgb(0xCF2323)            // Program, recording, streaming, muted
    static let green = rgb(0x157A3A)          // Preview
    static let amber = rgb(0xE08A1E)          // overlays, and a transition in progress
    /// A quiet brass face and edge, so it never competes with the main action or a tally.
    static var selected: Color { BroadcastColors.brass }
    /// The main action (CUT, AUTO): solid, with dark text.
    static var primary: Color { BroadcastColors.primaryActionBg }
    static var redLine: Color { isLight ? rgb(0xB91C1C) : rgb(0xF0524F) }
    static var greenLine: Color { isLight ? rgb(0x157A3A) : rgb(0x35B765) }
    static var amberLine: Color { isLight ? rgb(0x8A4B00) : rgb(0xF0A03C) }

    static let corner: CGFloat = 4
    static let gap: CGFloat = 6

    static func legend(on color: Color) -> Color {
        if color == amber { return .black }
        return .white
    }
}

struct ConsoleKeyStyle: ButtonStyle {
    var lit: Color? = nil
    var height: CGFloat = 26
    var width: CGFloat? = nil
    var fillsWidth = false
    var fontSize: CGFloat = 12
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        KeyBody(configuration: configuration, style: self)
    }

    private struct KeyBody: View {
        let configuration: Configuration
        let style: ConsoleKeyStyle
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        /// Lit with the selection colour, whatever the theme. In Black, brass is near white.
        private var isSelected: Bool { style.lit == Console.selected }

        private var legend: Color {
            if isSelected { return Console.selected }
            if let lit = style.lit { return Console.legend(on: lit) }
            return style.isPrimary ? BroadcastColors.primaryActionFg : Console.text
        }

        private var face: Color {
            if isSelected { return BroadcastColors.brassSoft }
            if let lit = style.lit { return lit }
            if style.isPrimary { return Console.primary.opacity(isHovered && isEnabled ? 0.88 : 1) }
            return isHovered && isEnabled ? Console.keyHover : Console.key
        }

        var body: some View {
            let cap = RoundedRectangle(cornerRadius: Console.corner)
            configuration.label
                .font(.system(size: style.fontSize, weight: style.isPrimary ? .bold : .semibold))
                .lineLimit(1)
                .foregroundStyle(legend.opacity(isEnabled ? 1 : 0.6))
                .padding(.horizontal, style.fillsWidth || style.width != nil ? 2 : 8)
                .frame(width: style.width)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .background(cap.fill(face).opacity(isEnabled ? 1 : 0.6))
                .overlay(cap.fill(Color.black.opacity(configuration.isPressed ? 0.3 : 0)).allowsHitTesting(false))
                .overlay(cap.strokeBorder(isSelected ? Console.selected.opacity(0.65) : Console.edge, lineWidth: 1).allowsHitTesting(false))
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
                           fillsWidth: Bool = false, fontSize: CGFloat = 12, isPrimary: Bool = false) -> ConsoleKeyStyle {
        ConsoleKeyStyle(lit: lit, height: height, width: width, fillsWidth: fillsWidth, fontSize: fontSize, isPrimary: isPrimary)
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
/// A level meter in dBFS (-60 dB at the bottom, 0 dB at the top): green, amber from about
/// -18 dB, red from about -5 dB. The highest recent peak stays lit for a moment.
struct ConsoleMeter: View {
    let level: Float
    var isVertical = false
    private let steps = 24
    @State private var hold = PeakHold()

    var body: some View {
        let lit = MeterScale.position(level) * Float(steps)
        let held = hold.step
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: 1)) : AnyLayout(HStackLayout(spacing: 1))
        layout {
            ForEach(0..<steps, id: \.self) { index in
                let step = isVertical ? steps - 1 - index : index
                Rectangle().fill(lit > Float(step) || step == held ? color(step) : Console.groove)
            }
        }
        .frame(width: isVertical ? 5 : nil, height: isVertical ? nil : 4)
        .onChange(of: level) { _, value in hold.update(Int(MeterScale.position(value) * Float(steps)) - 1) }
        .accessibilityHidden(true)
    }

    private func color(_ step: Int) -> Color {
        step >= 22 ? Console.redLine : (step >= 17 ? Console.amberLine : Console.greenLine)
    }
}

/// Keeps the highest step lit for 1.5 seconds, then lets it fall.
struct PeakHold {
    private(set) var step = -1
    private var since = Date.distantPast

    mutating func update(_ current: Int, now: Date = Date()) {
        if current >= step || now.timeIntervalSince(since) > 1.5 {
            step = current
            since = now
        }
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
                RoundedRectangle(cornerRadius: 2).fill(Console.groove).frame(width: 6)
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
                Rectangle().fill(Console.groove).frame(height: 6)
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
