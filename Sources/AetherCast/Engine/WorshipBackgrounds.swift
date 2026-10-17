import SwiftUI

/// Animated worship backgrounds drawn with Canvas. Everything is sized relative to the
/// frame, so they look the same on a thumbnail, the projector, and a 4K recording.
/// Motion is slow and low-contrast so text on top stays readable.
struct WorshipBackgroundCanvas: View {
    let pattern: SyntheticPatternType
    let t: Double
    
    var body: some View {
        Canvas { context, size in
            switch pattern {
            case .heavenlyLight: Self.heavenlyLight(&context, size, t)
            case .goldenBokeh: Self.goldenBokeh(&context, size, t)
            case .aurora: Self.aurora(&context, size, t)
            case .starryNight: Self.starryNight(&context, size, t)
            case .morningMist: Self.morningMist(&context, size, t)
            case .sunriseCross: Self.sunriseCross(&context, size, t)
            case .quietSlate: Self.quietSlate(&context, size, t)
            case .embers: Self.embers(&context, size, t)
            default: break
            }
        }
    }
    
    // MARK: Helpers
    
    /// Deterministic 0...1 value per index, so particles keep their identity between frames.
    private static func rand(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 73_856_093 ^ salt &* 19_349_663)
        x ^= x >> 33; x &*= 0xff51afd7ed558ccd; x ^= x >> 33; x &*= 0xc4ceb9fe1a85ec53; x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }
    
    private static func fill(_ c: inout GraphicsContext, _ size: CGSize, _ colors: [Color], vertical: Bool = true) {
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: colors),
            startPoint: .zero,
            endPoint: vertical ? CGPoint(x: 0, y: size.height) : CGPoint(x: size.width, y: 0)
        ))
    }
    
    /// A soft round light: bright centre fading to transparent.
    private static func glow(_ c: inout GraphicsContext, at p: CGPoint, radius r: CGFloat, color: Color) {
        let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        c.fill(Path(ellipseIn: rect), with: .radialGradient(
            Gradient(colors: [color, color.opacity(0)]), center: p, startRadius: 0, endRadius: r
        ))
    }
    
    private static func vignette(_ c: inout GraphicsContext, _ size: CGSize, strength: Double = 0.55) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [.clear, .black.opacity(strength)]),
            center: center, startRadius: min(size.width, size.height) * 0.35, endRadius: max(size.width, size.height) * 0.75
        ))
    }
    
    // MARK: Patterns
    
    /// Slowly turning rays of warm light from above.
    private static func heavenlyLight(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.22, green: 0.16, blue: 0.08), Color(red: 0.05, green: 0.04, blue: 0.03)])
        let origin = CGPoint(x: s.width * 0.5, y: -s.height * 0.15)
        let length = hypot(s.width, s.height) * 1.2
        let rays = 14
        for i in 0..<rays {
            let base = Double(i) / Double(rays) * .pi + .pi * 0.02
            let angle = base + sin(t * 0.08 + Double(i)) * 0.05
            let spread = 0.035 + rand(i, 1) * 0.04
            let alpha = 0.06 + 0.06 * (0.5 + 0.5 * sin(t * 0.4 + Double(i) * 1.7))
            var ray = Path()
            ray.move(to: origin)
            ray.addLine(to: CGPoint(x: origin.x + cos(angle - spread) * length, y: origin.y + sin(angle - spread) * length))
            ray.addLine(to: CGPoint(x: origin.x + cos(angle + spread) * length, y: origin.y + sin(angle + spread) * length))
            ray.closeSubpath()
            c.fill(ray, with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.88, blue: 0.6).opacity(alpha * 2.2), .clear]),
                center: origin, startRadius: 0, endRadius: length * 0.75
            ))
        }
        glow(&c, at: CGPoint(x: s.width * 0.5, y: 0), radius: s.height * 0.6, color: Color(red: 1, green: 0.85, blue: 0.55).opacity(0.35))
        vignette(&c, s, strength: 0.5)
    }
    
    /// Soft out-of-focus lights drifting upward.
    private static func goldenBokeh(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.12, green: 0.07, blue: 0.03), Color(red: 0.04, green: 0.02, blue: 0.02)])
        for i in 0..<34 {
            let speed = 0.008 + rand(i, 2) * 0.012
            let y = (1.15 - (rand(i, 3) + t * speed).truncatingRemainder(dividingBy: 1.3)) * s.height
            let x = (rand(i, 4) + sin(t * 0.1 + Double(i)) * 0.02) * s.width
            let r = s.height * (0.03 + rand(i, 5) * 0.08)
            let warm = rand(i, 6)
            let color = Color(red: 1, green: 0.6 + warm * 0.3, blue: 0.25 + warm * 0.2)
            glow(&c, at: CGPoint(x: x, y: y), radius: r, color: color.opacity(0.18 + rand(i, 7) * 0.22))
        }
        vignette(&c, s)
    }
    
    /// Flowing green and teal curtains of light.
    private static func aurora(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.02, green: 0.04, blue: 0.10), Color(red: 0.01, green: 0.02, blue: 0.05)])
        let bands: [(Color, Double, Double)] = [
            (Color(red: 0.15, green: 0.85, blue: 0.55), 0.38, 0.0),
            (Color(red: 0.10, green: 0.60, blue: 0.85), 0.50, 2.1),
            (Color(red: 0.45, green: 0.30, blue: 0.85), 0.30, 4.2)
        ]
        for (color, yBase, phase) in bands {
            var band = Path()
            let steps = 48
            band.move(to: CGPoint(x: 0, y: s.height))
            for k in 0...steps {
                let x = Double(k) / Double(steps)
                let wave = sin(x * 5 + t * 0.25 + phase) * 0.06 + sin(x * 11 - t * 0.17 + phase) * 0.025
                band.addLine(to: CGPoint(x: x * s.width, y: (yBase + wave) * s.height))
            }
            band.addLine(to: CGPoint(x: s.width, y: s.height))
            band.closeSubpath()
            c.fill(band, with: .linearGradient(
                Gradient(colors: [color.opacity(0.35), color.opacity(0.08), .clear]),
                startPoint: CGPoint(x: 0, y: s.height * (yBase - 0.08)),
                endPoint: CGPoint(x: 0, y: s.height * (yBase + 0.45))
            ))
        }
        vignette(&c, s, strength: 0.45)
    }
    
    /// Deep blue sky with twinkling stars and one bright star.
    private static func starryNight(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.01, green: 0.02, blue: 0.07), Color(red: 0.05, green: 0.08, blue: 0.20)])
        for i in 0..<180 {
            let p = CGPoint(x: rand(i, 8) * s.width, y: rand(i, 9) * s.height * 0.95)
            let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * (0.6 + rand(i, 10) * 1.6) + Double(i)))
            let r = s.height * (0.0012 + rand(i, 11) * 0.0025)
            c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                   with: .color(.white.opacity(twinkle * (0.4 + rand(i, 12) * 0.6))))
        }
        let star = CGPoint(x: s.width * 0.72, y: s.height * 0.22)
        let pulse = 0.85 + 0.15 * sin(t * 0.8)
        glow(&c, at: star, radius: s.height * 0.12 * pulse, color: Color(red: 0.85, green: 0.9, blue: 1).opacity(0.35))
        glow(&c, at: star, radius: s.height * 0.025, color: .white)
        vignette(&c, s, strength: 0.4)
    }
    
    /// Drifting fog over cool blue-grey; very calm.
    private static func morningMist(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.32, green: 0.38, blue: 0.46), Color(red: 0.12, green: 0.15, blue: 0.20)])
        for i in 0..<9 {
            let speed = 0.004 + rand(i, 13) * 0.006
            let x = ((rand(i, 14) + t * speed).truncatingRemainder(dividingBy: 1.4) - 0.2) * s.width
            let y = (0.35 + rand(i, 15) * 0.6) * s.height
            let r = s.height * (0.35 + rand(i, 16) * 0.35)
            let rect = CGRect(x: x - r * 1.6, y: y - r * 0.45, width: r * 3.2, height: r * 0.9)
            c.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: [.white.opacity(0.10 + rand(i, 17) * 0.08), .clear]),
                center: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0, endRadius: r * 1.6
            ))
        }
        vignette(&c, s, strength: 0.45)
    }
    
    /// Sunrise over hills with a cross silhouette; the sun glow breathes slowly.
    private static func sunriseCross(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.16, green: 0.10, blue: 0.24), Color(red: 0.75, green: 0.38, blue: 0.20), Color(red: 0.98, green: 0.72, blue: 0.40)])
        let sun = CGPoint(x: s.width * 0.5, y: s.height * 0.74)
        let pulse = 0.92 + 0.08 * sin(t * 0.35)
        glow(&c, at: sun, radius: s.height * 0.65 * pulse, color: Color(red: 1, green: 0.85, blue: 0.55).opacity(0.55))
        glow(&c, at: sun, radius: s.height * 0.12, color: Color(red: 1, green: 0.95, blue: 0.8))
        
        // Back and front hills
        for (depth, shade) in [(0.70, 0.18), (0.80, 0.07)] {
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: s.height))
            for k in 0...40 {
                let x = Double(k) / 40
                let y = depth + sin(x * 3.4 + depth * 10) * 0.035 + sin(x * 9 + depth) * 0.012
                hill.addLine(to: CGPoint(x: x * s.width, y: y * s.height))
            }
            hill.addLine(to: CGPoint(x: s.width, y: s.height))
            hill.closeSubpath()
            c.fill(hill, with: .color(Color(red: shade, green: shade * 0.7, blue: shade * 0.9)))
        }
        // Cross on the front hill
        let h = s.height * 0.26, w = h * 0.07
        let base = CGPoint(x: s.width * 0.5, y: s.height * 0.79)
        c.fill(Path(CGRect(x: base.x - w / 2, y: base.y - h, width: w, height: h)), with: .color(.black.opacity(0.92)))
        c.fill(Path(CGRect(x: base.x - h * 0.3, y: base.y - h * 0.76, width: h * 0.6, height: w)), with: .color(.black.opacity(0.92)))
        vignette(&c, s, strength: 0.35)
    }
    
    /// Nearly still dark slate with a slow soft highlight: the most readable for long passages.
    private static func quietSlate(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.13, green: 0.15, blue: 0.18), Color(red: 0.06, green: 0.07, blue: 0.09)])
        let p = CGPoint(x: s.width * (0.5 + sin(t * 0.05) * 0.25), y: s.height * (0.35 + cos(t * 0.04) * 0.1))
        glow(&c, at: p, radius: s.width * 0.6, color: Color(red: 0.45, green: 0.52, blue: 0.62).opacity(0.18))
        vignette(&c, s, strength: 0.4)
    }
    
    /// Rising sparks over deep red, like fire.
    private static func embers(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        fill(&c, s, [Color(red: 0.06, green: 0.01, blue: 0.01), Color(red: 0.28, green: 0.05, blue: 0.02)])
        glow(&c, at: CGPoint(x: s.width * 0.5, y: s.height * 1.1), radius: s.height * 0.9,
             color: Color(red: 0.95, green: 0.35, blue: 0.08).opacity(0.35 + 0.08 * sin(t * 0.9)))
        for i in 0..<70 {
            let speed = 0.02 + rand(i, 18) * 0.05
            let progress = (rand(i, 19) + t * speed).truncatingRemainder(dividingBy: 1)
            let x = (rand(i, 20) + sin(t * 0.6 + Double(i)) * 0.015) * s.width
            let y = (1.05 - progress * 1.15) * s.height
            let r = s.height * (0.002 + rand(i, 21) * 0.005)
            let fade = sin(progress * .pi)
            glow(&c, at: CGPoint(x: x, y: y), radius: r * 4, color: Color(red: 1, green: 0.55 + rand(i, 22) * 0.3, blue: 0.15).opacity(0.8 * fade))
        }
        vignette(&c, s, strength: 0.5)
    }
}
