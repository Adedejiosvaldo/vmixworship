import SwiftUI

/// AetherCast's own glyph set. Drawn on a 16×16 grid, one stroke weight, round caps —
/// used only on content types and transport keys. Everything else is a text label.
public enum AetherGlyph: String, CaseIterable, Sendable {
    case song, scripture, slides, camera, screen, media, lowerThird, stage, projector
    case cue, live, cut, fadeToBlack, auto, add
}

public struct AetherIcon: View {
    public let glyph: AetherGlyph
    public var size: CGFloat
    public var weight: CGFloat

    public init(_ glyph: AetherGlyph, size: CGFloat = 14, weight: CGFloat = 1.4) {
        self.glyph = glyph
        self.size = size
        self.weight = weight
    }

    public var body: some View {
        ZStack {
            GlyphStroke(glyph: glyph)
                .stroke(style: StrokeStyle(lineWidth: weight * size / 16, lineCap: .round, lineJoin: .round))
            GlyphFill(glyph: glyph)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Maps 16-unit grid coordinates into the drawing rect.
private struct Grid {
    let r: CGRect
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x / 16 * r.width, y: r.minY + y / 16 * r.height) }
    func s(_ v: CGFloat) -> CGFloat { v / 16 * r.width }
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(origin: p(x, y), size: CGSize(width: s(w), height: s(h)))
    }
}

private struct GlyphStroke: Shape {
    let glyph: AetherGlyph

    func path(in r: CGRect) -> Path {
        let g = Grid(r: r)
        var path = Path()
        switch glyph {
        case .song:
            // Eighth note: head, stem, a flag that curls like a ribbon.
            path.addEllipse(in: g.rect(3, 10, 4.6, 3.6))
            path.move(to: g.p(7.6, 11.8)); path.addLine(to: g.p(7.6, 2.5))
            path.addCurve(to: g.p(12.5, 7.5), control1: g.p(9.5, 4), control2: g.p(13, 4.5))
        case .scripture:
            // Open book, pages sagging at the spine.
            path.move(to: g.p(8, 4.2))
            path.addQuadCurve(to: g.p(1.8, 3.4), control: g.p(5, 2.6))
            path.addLine(to: g.p(1.8, 12.6))
            path.addQuadCurve(to: g.p(8, 13.4), control: g.p(5, 11.8))
            path.addQuadCurve(to: g.p(14.2, 12.6), control: g.p(11, 11.8))
            path.addLine(to: g.p(14.2, 3.4))
            path.addQuadCurve(to: g.p(8, 4.2), control: g.p(11, 2.6))
            path.addLine(to: g.p(8, 13.4))
        case .slides:
            path.addRoundedRect(in: g.rect(1.5, 4.5, 10.5, 8), cornerSize: CGSize(width: g.s(1.2), height: g.s(1.2)))
            path.move(to: g.p(4, 2.5)); path.addLine(to: g.p(14.5, 2.5)); path.addLine(to: g.p(14.5, 10))
        case .camera:
            path.addRoundedRect(in: g.rect(1.5, 4.5, 9.5, 7.5), cornerSize: CGSize(width: g.s(1.4), height: g.s(1.4)))
            path.move(to: g.p(11, 7)); path.addLine(to: g.p(14.5, 5)); path.addLine(to: g.p(14.5, 11.5)); path.addLine(to: g.p(11, 9.5))
        case .screen:
            path.addRoundedRect(in: g.rect(1.5, 2.5, 13, 8.5), cornerSize: CGSize(width: g.s(1.2), height: g.s(1.2)))
            path.move(to: g.p(8, 11)); path.addLine(to: g.p(8, 13.5))
            path.move(to: g.p(5, 13.5)); path.addLine(to: g.p(11, 13.5))
        case .media:
            path.addRoundedRect(in: g.rect(1.5, 2.5, 13, 11), cornerSize: CGSize(width: g.s(1.4), height: g.s(1.4)))
            path.move(to: g.p(1.8, 11.5)); path.addLine(to: g.p(6, 7.5)); path.addLine(to: g.p(9, 10)); path.addLine(to: g.p(11, 8.5)); path.addLine(to: g.p(14.2, 11))
        case .lowerThird:
            path.addRoundedRect(in: g.rect(1.5, 2.5, 13, 11), cornerSize: CGSize(width: g.s(1.4), height: g.s(1.4)))
        case .stage:
            // Floor wedge confidence monitor, angled toward the singer.
            path.move(to: g.p(2, 13.5)); path.addLine(to: g.p(14, 13.5))
            path.move(to: g.p(3.5, 13.5)); path.addLine(to: g.p(5.5, 5)); path.addLine(to: g.p(13, 7.5)); path.addLine(to: g.p(12, 13.5))
        case .projector:
            // Box casting a widening beam onto a screen.
            path.addRoundedRect(in: g.rect(1.5, 8.5, 5.5, 4.5), cornerSize: CGSize(width: g.s(1.1), height: g.s(1.1)))
            path.move(to: g.p(7, 9.6)); path.addLine(to: g.p(12.5, 4.5))
            path.move(to: g.p(7, 11.9)); path.addLine(to: g.p(12.5, 12.5))
            path.move(to: g.p(14.5, 3)); path.addLine(to: g.p(14.5, 14))
        case .cue:
            path.addEllipse(in: g.rect(3.5, 3.5, 9, 9))
        case .live:
            path.addEllipse(in: g.rect(2, 2, 12, 12))
        case .cut:
            // Two frames meeting edge to edge — a hard cut.
            path.move(to: g.p(2, 3.5)); path.addLine(to: g.p(7, 3.5)); path.addLine(to: g.p(7, 12.5)); path.addLine(to: g.p(2, 12.5))
            path.move(to: g.p(14, 3.5)); path.addLine(to: g.p(9, 3.5)); path.addLine(to: g.p(9, 12.5)); path.addLine(to: g.p(14, 12.5))
        case .fadeToBlack:
            path.addEllipse(in: g.rect(2, 2, 12, 12))
        case .auto:
            path.addArc(center: g.p(8, 8), radius: g.s(5.5), startAngle: .degrees(200), endAngle: .degrees(520), clockwise: false)
            path.move(to: g.p(1.8, 5)); path.addLine(to: g.p(2.9, 6.3)); path.addLine(to: g.p(4.6, 5.4))
        case .add:
            path.move(to: g.p(8, 3)); path.addLine(to: g.p(8, 13))
            path.move(to: g.p(3, 8)); path.addLine(to: g.p(13, 8))
        }
        return path
    }
}

/// Solid parts of glyphs (drawn under the same foreground colour).
private struct GlyphFill: View {
    let glyph: AetherGlyph

    var body: some View {
        GeometryReader { geo in
            let g = Grid(r: CGRect(origin: .zero, size: geo.size))
            switch glyph {
            case .lowerThird:
                Path(roundedRect: g.rect(3.5, 9.5, 9, 2), cornerRadius: g.s(0.6)).fill()
            case .live:
                Path(ellipseIn: g.rect(5, 5, 6, 6)).fill()
            case .cue:
                Path(ellipseIn: g.rect(6.5, 6.5, 3, 3)).fill()
            case .fadeToBlack:
                Path { p in
                    p.addArc(center: g.p(8, 8), radius: g.s(6), startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                    p.closeSubpath()
                }.fill()
            case .projector:
                Path(ellipseIn: g.rect(3.1, 9.6, 2.3, 2.3)).fill()
            case .song:
                Path(ellipseIn: g.rect(3, 10, 4.6, 3.6)).fill()
            default:
                EmptyView()
            }
        }
    }
}

public extension ScheduleItemType {
    var glyph: AetherGlyph {
        switch self {
        case .song: return .song
        case .scripture: return .scripture
        case .sermon: return .slides
        case .media: return .media
        case .countdown, .switcherCue: return .slides
        }
    }
}
