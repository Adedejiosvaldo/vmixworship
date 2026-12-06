import SwiftUI

/// One piece of background art. The seed decides every detail, so the same seed always
/// draws the same picture on every screen, and a new seed is a picture nobody else has.
public struct Artwork: Codable, Hashable, Sendable {
    public enum Design: String, Codable, CaseIterable, Identifiable, Sendable {
        case mendedGold, stainedLight, veil, livingWater, oliveGrove, indigoCloth, heavens, harvest

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .mendedGold: return "Mended in Gold"
            case .stainedLight: return "Stained Light"
            case .veil: return "The Veil"
            case .livingWater: return "Living Water"
            case .oliveGrove: return "Olive Grove"
            case .indigoCloth: return "Indigo Cloth"
            case .heavens: return "The Heavens"
            case .harvest: return "Harvest"
            }
        }

        /// Names of this design's colourings, in `palette` order.
        public var palettes: [String] {
            switch self {
            case .mendedGold: return ["Black", "Celadon", "Oxblood"]
            case .stainedLight: return ["Jewel", "Dawn", "Sea"]
            case .veil: return ["Purple", "Scarlet", "Blue"]
            case .livingWater: return ["Teal", "Deep Blue", "Moss"]
            case .oliveGrove: return ["Clay", "Olive", "Dusk"]
            case .indigoCloth: return ["Indigo", "Madder", "Walnut"]
            case .heavens: return ["Midnight", "Bronze", "Emerald"]
            case .harvest: return ["Amber", "Rose", "Moonlight"]
            }
        }
    }

    public var design: Design
    public var seed: Int
    public var palette: Int

    public init(_ design: Design, seed: Int = 1, palette: Int = 0) {
        self.design = design
        self.seed = seed
        self.palette = palette
    }

    /// The same design and colours, drawn differently.
    public func newVersion() -> Artwork {
        Artwork(design, seed: Int.random(in: 1000...999_999), palette: palette)
    }
}

extension Artwork.Design {
    /// The font and text position made for this design.
    public var textStyle: SlideTextStyle {
        switch self {
        case .mendedGold: return SlideTextStyle(fontName: "Cochin", horizontal: .left)
        case .stainedLight: return SlideTextStyle(fontName: "Palatino", horizontal: .left)
        case .veil: return SlideTextStyle(fontName: "Baskerville", horizontal: .left)
        case .livingWater: return SlideTextStyle(fontName: "Optima", horizontal: .left)
        case .oliveGrove: return SlideTextStyle(fontName: "Hoefler Text", horizontal: .left)
        case .indigoCloth: return SlideTextStyle(fontName: "Gill Sans")
        case .heavens: return SlideTextStyle(fontName: "Didot", horizontal: .left)
        case .harvest: return SlideTextStyle(fontName: "Charter", vertical: .top)
        }
    }
}

struct ArtworkView: View {
    let artwork: Artwork
    var animated = true

    var body: some View {
        // 30 a second is plenty for movement this slow.
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { timeline in
            let t = animated ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000) : 40
            Canvas { context, size in
                ArtworkPainter(artwork: artwork, size: size, t: t).draw(&context)
            }
        }
        .clipped()
    }
}

/// Draws in units of the picture's height, so a thumbnail, the projector and a 4K
/// recording all match. Everything stays dark enough behind the words for light text.
struct ArtworkPainter {
    let artwork: Artwork
    let size: CGSize
    let t: Double

    private var h: Double { size.height }
    /// Width in units of height (1.78 for 16:9).
    private var wide: Double { size.width / max(1, size.height) }

    func draw(_ c: inout GraphicsContext) {
        switch artwork.design {
        case .mendedGold: mendedGold(&c)
        case .stainedLight: stainedLight(&c)
        case .veil: veil(&c)
        case .livingWater: livingWater(&c)
        case .oliveGrove: oliveGrove(&c)
        case .indigoCloth: indigoCloth(&c)
        case .heavens: heavens(&c)
        case .harvest: harvest(&c)
        }
    }

    // MARK: Helpers

    /// The same 0...1 value every time for this seed, index and purpose.
    private func rand(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(bitPattern: Int64(artwork.seed)) &* 0x9E37_79B9_7F4A_7C15
        x ^= UInt64(bitPattern: Int64(i)) &* 0xBF58_476D_1CE4_E5B9
        x ^= UInt64(bitPattern: Int64(salt)) &* 0x94D0_49BB_1331_11EB
        x ^= x >> 30; x &*= 0xBF58_476D_1CE4_E5B9
        x ^= x >> 27; x &*= 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return Double(x % 1_000_000) / 1_000_000
    }
    private func rand(_ i: Int, _ salt: Int, _ range: ClosedRange<Double>) -> Double {
        range.lowerBound + rand(i, salt) * (range.upperBound - range.lowerBound)
    }

    private func pick<T>(_ options: [T]) -> T { options[min(max(0, artwork.palette), options.count - 1)] }
    private func rgb(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    private func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * h, y: y * h) }
    private var frame: Path { Path(CGRect(origin: .zero, size: size)) }

    private func fill(_ c: inout GraphicsContext, _ colors: [Color], from: UnitPoint = .top, to: UnitPoint = .bottom) {
        c.fill(frame, with: .linearGradient(
            Gradient(colors: colors),
            startPoint: CGPoint(x: from.x * size.width, y: from.y * size.height),
            endPoint: CGPoint(x: to.x * size.width, y: to.y * size.height)))
    }
    private func glow(_ c: inout GraphicsContext, _ p: CGPoint, _ radius: Double, _ color: Color, _ alpha: Double) {
        let r = radius * h
        c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .radialGradient(
            Gradient(colors: [color.opacity(alpha), color.opacity(alpha * 0.35), color.opacity(0)]),
            center: p, startRadius: 0, endRadius: r))
    }
    private func smooth(_ points: [CGPoint], closed: Bool) -> Path {
        var path = Path()
        guard points.count > 2 else { return path }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        if closed {
            path.move(to: mid(points[points.count - 1], points[0]))
            for i in points.indices { path.addQuadCurve(to: mid(points[i], points[(i + 1) % points.count]), control: points[i]) }
            path.closeSubpath()
        } else {
            path.move(to: points[0])
            for i in 1..<(points.count - 1) { path.addQuadCurve(to: mid(points[i], points[i + 1]), control: points[i]) }
            path.addLine(to: points[points.count - 1])
        }
        return path
    }
    /// A pointed leaf or grain from `base`, at `angle`.
    private func addLeaf(_ path: inout Path, _ base: CGPoint, _ angle: Double, _ length: Double, _ width: Double) {
        let l = length * h, w = width * h
        let dx = cos(angle), dy = sin(angle)
        let tip = CGPoint(x: base.x + dx * l, y: base.y + dy * l)
        let m = CGPoint(x: base.x + dx * l * 0.5, y: base.y + dy * l * 0.5)
        path.move(to: base)
        path.addQuadCurve(to: tip, control: CGPoint(x: m.x - dy * w, y: m.y + dx * w))
        path.addQuadCurve(to: base, control: CGPoint(x: m.x + dy * w, y: m.y - dx * w))
    }

    // MARK: Mended in Gold — "we have this treasure in jars of clay"

    private func mendedGold(_ c: inout GraphicsContext) {
        let glaze = pick([[0x23252B, 0x08090B, 0x59606E], [0x1F3A34, 0x0A1613, 0x5FA08E], [0x3A1216, 0x130507, 0xA04545]] as [[UInt32]])
        fill(&c, [rgb(glaze[0]), rgb(glaze[1])], from: .topTrailing, to: .bottomLeading)

        // Pottery breaks one crack at a time, and each new crack stops at an older one.
        var shards: [[CGPoint]] = [[P(-0.1, -0.1), P(wide + 0.1, -0.1), P(wide + 0.1, 1.1), P(-0.1, 1.1)]]
        var cracks: [(points: [CGPoint], width: Double)] = []
        func area(_ poly: [CGPoint]) -> Double {
            var sum = 0.0
            for i in poly.indices {
                let a = poly[i], b = poly[(i + 1) % poly.count]
                sum += a.x * b.y - b.x * a.y
            }
            return abs(sum) / 2 / (h * h)
        }
        for n in 0..<9 {
            // Break the biggest piece; pieces on the right count for more, so the words stay clear.
            func weight(_ poly: [CGPoint]) -> Double {
                let middle = poly.map(\.x).reduce(0, +) / Double(poly.count) / h / wide
                return area(poly) * (0.25 + max(0, middle) * 1.6)
            }
            guard let target = shards.indices.max(by: { weight(shards[$0]) < weight(shards[$1]) }) else { break }
            let poly = shards[target]
            // Crack across the piece's long direction, near its middle.
            var longest = 0.0, axis = 0.0
            for a in poly {
                for b in poly where hypot(b.x - a.x, b.y - a.y) > longest {
                    longest = hypot(b.x - a.x, b.y - a.y)
                    axis = atan2(b.y - a.y, b.x - a.x)
                }
            }
            let box = poly.reduce(CGRect(origin: poly[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            let middle = CGPoint(x: box.midX + cos(axis) * longest * rand(n, 1, -0.12...0.12),
                                 y: box.midY + sin(axis) * longest * rand(n, 1, -0.12...0.12))
            let turn = axis + .pi / 2 + rand(n, 2, -0.5...0.5)
            // The nearest side in each direction.
            var ahead: (side: Int, at: Double)?, behind: (side: Int, at: Double)?
            for k in poly.indices {
                let a = poly[k], b = poly[(k + 1) % poly.count]
                let ex = b.x - a.x, ey = b.y - a.y
                let cross = cos(turn) * ey - sin(turn) * ex
                guard abs(cross) > 0.0001 else { continue }
                let at = ((a.x - middle.x) * ey - (a.y - middle.y) * ex) / cross
                let f = ((a.x - middle.x) * sin(turn) - (a.y - middle.y) * cos(turn)) / cross
                guard f >= 0, f < 1 else { continue }
                if at > 0, at < ahead?.at ?? .infinity { ahead = (k, at) }
                if at <= 0, at > behind?.at ?? -.infinity { behind = (k, at) }
            }
            guard let start = behind, let end = ahead, start.side != end.side else { continue }
            let first = start.side, second = end.side
            let from = CGPoint(x: middle.x + cos(turn) * start.at, y: middle.y + sin(turn) * start.at)
            let to = CGPoint(x: middle.x + cos(turn) * end.at, y: middle.y + sin(turn) * end.at)

            // A long, slow bow with small knocks in it.
            let steps = 14, dx = to.x - from.x, dy = to.y - from.y
            let bow = rand(n, 3, -0.07...0.07)
            var crack: [CGPoint] = []
            for k in 0...steps {
                let f = Double(k) / Double(steps)
                let knock = k == 0 || k == steps ? 0 : rand(n * 40 + k, 4, -0.012...0.012)
                let off = sin(f * .pi) * bow + knock
                crack.append(CGPoint(x: from.x + dx * f - dy * off, y: from.y + dy * f + dx * off))
            }
            cracks.append((crack, max(0.0030, 0.0078 - Double(n) * 0.0006)))

            let lo = min(first, second), hi = max(first, second)
            let path = first < second ? crack : crack.reversed()
            shards[target] = Array(poly[0...lo]) + path + Array(poly[(hi + 1)...])
            shards.append(Array(poly[(lo + 1)...hi]) + path.reversed())
        }

        // Each piece of the pot catches the light slightly differently.
        for (i, shard) in shards.enumerated() {
            var piece = Path()
            piece.addLines(shard)
            piece.closeSubpath()
            let box = piece.boundingRect
            c.fill(piece, with: .linearGradient(
                Gradient(colors: [rgb(glaze[2]).opacity(0.05 + rand(i, 6) * 0.20), rgb(glaze[2]).opacity(0.01)]),
                startPoint: CGPoint(x: box.maxX, y: box.minY), endPoint: CGPoint(x: box.minX, y: box.maxY)))
        }
        glow(&c, P(wide * 0.85, 0.1), 0.9, rgb(0xE9B44C), 0.10)

        // Gold laid by hand is never one width, so each seam is a shape rather than a line.
        var gold = Path()
        for (n, crack) in cracks.enumerated() {
            var left: [CGPoint] = [], right: [CGPoint] = []
            let pts = crack.points
            for k in pts.indices {
                let a = pts[max(0, k - 1)], b = pts[min(pts.count - 1, k + 1)]
                let len = max(0.001, hypot(b.x - a.x, b.y - a.y))
                // Gold pools where a seam meets another.
                let pool = k == 0 || k == pts.count - 1 ? 1.5 : 1.0
                let w = crack.width * h * rand(n * 40 + k, 8, 0.45...1.15) * pool
                let nx = -(b.y - a.y) / len * w, ny = (b.x - a.x) / len * w
                left.append(CGPoint(x: pts[k].x + nx, y: pts[k].y + ny))
                right.append(CGPoint(x: pts[k].x - nx, y: pts[k].y - ny))
            }
            var seam = Path()
            seam.addLines(left + right.reversed())
            seam.closeSubpath()
            gold.addPath(seam)
        }
        c.fill(gold.offsetBy(dx: 0.003 * h, dy: 0.004 * h), with: .color(.black.opacity(0.55)))
        // A slow gleam travels across the gold.
        let gleam = (t * 0.035).truncatingRemainder(dividingBy: 1.6) - 0.3
        func shine(_ dim: UInt32, _ bright: UInt32) -> GraphicsContext.Shading {
            let at = [gleam - 0.18, gleam, gleam + 0.18].map { min(1, max(0, $0)) }
            return .linearGradient(Gradient(stops: [
                .init(color: rgb(dim), location: at[0]), .init(color: rgb(bright), location: at[1]), .init(color: rgb(dim), location: at[2])
            ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height))
        }
        c.fill(gold, with: shine(0xB98233, 0xF3CE7C))
        c.stroke(gold, with: shine(0x7A5019, 0xC99745), lineWidth: 0.0012 * h)
        // The raised middle of each seam.
        for crack in cracks {
            var ridge = Path()
            ridge.addLines(crack.points.map { CGPoint(x: $0.x - 0.0010 * h, y: $0.y - 0.0014 * h) })
            c.stroke(ridge, with: shine(0xE2B562, 0xFFF3CE), style: StrokeStyle(lineWidth: crack.width * 0.28 * h, lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: Stained Light

    private func stainedLight(_ c: inout GraphicsContext) {
        fill(&c, [rgb(0x2E2925), rgb(0x3A332D), rgb(0x1A1715)], from: .topLeading, to: .bottomTrailing)
        // Stone blocks, each a slightly different shade.
        let course = 1 / 5.5
        for row in 0..<6 {
            for block in -1..<5 {
                let key = row * 9 + block + 1
                let x = (Double(block) + (row % 2 == 0 ? 0.5 : 0)) * 0.52 + rand(key, 1, -0.05...0.05)
                let next = (Double(block + 1) + (row % 2 == 0 ? 0.5 : 0)) * 0.52 + rand(key + 1, 1, -0.05...0.05)
                let stone = CGRect(x: (x + 0.003) * h, y: (Double(row) * course + 0.003) * h, width: (next - x - 0.006) * h, height: (course - 0.006) * h)
                c.fill(Path(roundedRect: stone, cornerRadius: 0.006 * h), with: .color(rgb(0x8A7A69).opacity(rand(key, 2, 0.02...0.11))))
            }
        }

        let glass = pick([
            [0xE0202E, 0x2F62F0, 0xF2AE1C, 0x14A56F, 0x9238E0, 0x1FBFD2],
            [0xF28482, 0xF6BD60, 0xE56B6F, 0xC9627F, 0xF7A072, 0xA07AD6],
            [0x0A8FD6, 0x00B8B0, 0x48CAE4, 0x3A86C8, 0x7FD1AE, 0x5B8DEF]
        ] as [[UInt32]])
        let cloud = 0.86 + 0.14 * sin(t * 0.13) * sin(t * 0.07 + 1)
        let lean = rand(0, 4, 0.30...0.42)

        // Light from three tall windows, slanting across the stone. Light has soft edges,
        // so every pane is blurred together.
        c.drawLayer { layer in
            layer.addFilter(.blur(radius: 0.0055 * h))
            layer.blendMode = .plusLighter
            for window in 0..<3 {
                let middle = wide * 0.62 + Double(window) * 0.31, width = 0.225
                let top = window == 1 ? 0.03 : 0.10, bottom = 0.93
                func cast(_ u: Double, _ v: Double) -> CGPoint {
                    P(middle + (u - 0.5) * width - (v - 0.5) * lean, top + v * (bottom - top) + (u - 0.5) * 0.05)
                }
                // A pointed arch: two curves meeting at the top.
                let arch = 0.24
                var opening = Path()
                opening.move(to: cast(0, 1))
                opening.addLine(to: cast(0, arch))
                opening.addQuadCurve(to: cast(0.5, 0), control: cast(0.04, arch * 0.35))
                opening.addQuadCurve(to: cast(1, arch), control: cast(0.96, arch * 0.35))
                opening.addLine(to: cast(1, 1))
                opening.closeSubpath()

                var light = layer
                light.clip(to: opening)
                let rows = 9, columns = 3
                func corner(_ col: Int, _ row: Int) -> CGPoint {
                    let inside = col > 0 && col < columns
                    let key = window * 1000 + row * 10 + col
                    return cast(Double(col) / Double(columns) + (inside ? rand(key, 5, -0.12...0.12) : 0),
                                Double(row) / Double(rows) + (row > 0 && row < rows ? rand(key, 6, -0.034...0.034) : 0))
                }
                for row in 0..<rows {
                    for col in 0..<columns {
                        let key = window * 1000 + row * 10 + col
                        let color = rgb(glass[Int(rand(key, 7) * 5.999)])
                        let strength = (0.50 + rand(key, 8) * 0.38) * cloud * (1 - Double(row) / Double(rows) * 0.45)
                        let four = [corner(col, row), corner(col + 1, row), corner(col + 1, row + 1), corner(col, row + 1)]
                        let mx = four.map(\.x).reduce(0, +) / 4, my = four.map(\.y).reduce(0, +) / 4
                        var pane = Path()
                        pane.addLines(four.map { CGPoint(x: mx + ($0.x - mx) * 0.91, y: my + ($0.y - my) * 0.91) })
                        pane.closeSubpath()
                        light.fill(pane, with: .color(color.opacity(strength)))
                    }
                }
            }
        }
        var air = c
        air.blendMode = .plusLighter
        // The glow the colours throw on the stone around them.
        for i in 0..<5 {
            glow(&air, P(wide * 0.52 + Double(i) * 0.20, rand(i, 13, 0.25...0.8)), 0.42, rgb(glass[i]), 0.13 * cloud)
        }
        // Dust in the beam.
        for i in 0..<40 {
            let x = rand(i, 9, 0.30...1.0) * wide + sin(t * 0.09 + Double(i)) * 0.03
            let y = (rand(i, 10) + t * rand(i, 11, 0.002...0.006)).truncatingRemainder(dividingBy: 1)
            glow(&air, P(x, y), rand(i, 12, 0.002...0.006), rgb(0xFFE9C9), 0.5 * (0.5 + 0.5 * sin(t * 0.5 + Double(i) * 2)))
        }
    }

    // MARK: The Veil — "torn in two from top to bottom"

    private func veil(_ c: inout GraphicsContext) {
        let cloth = pick([[0x16081F, 0x7B3AA6], [0x1C0507, 0xB02A34], [0x050D22, 0x2F62C0]] as [[UInt32]])
        let tear = rand(0, 1, 0.72...0.80) * wide
        // Light behind the cloth, seen only through the tear.
        fill(&c, [rgb(0xD69C62), rgb(0xC4853C), rgb(0x8A5220)])

        // Cloth rips along its weave: long slanting runs, then a short step across.
        let rows = 90
        func run(_ y: Double, _ salt: Int) -> Double {
            let k = y * 13, i = Int(k.rounded(.down)), f = k - Double(i)
            let eased = f < 0.8 ? f * 0.35 : 0.28 + (f - 0.8) * 3.6
            return rand(i, salt, -1...1) * (1 - eased) + rand(i + 1, salt, -1...1) * eased
        }
        func edge(_ side: Double, _ y: Double) -> Double {
            let opening = 0.004 + 0.062 * pow(1 - y, 1.3)
            let sway = sin(y * 3 + t * 0.30 + side) * 0.005 * (1 - y * 0.5)
            let line = run(y, 2) * 0.022 + sin(y * 5 + rand(0, 3) * 6) * 0.020 // both edges follow one rip
            return tear + line + side * opening + run(y, side < 0 ? 4 : 5) * 0.006 + sway
        }
        for side in [-1.0, 1.0] {
            var half = Path()
            half.move(to: P(side < 0 ? 0 : wide, 0))
            for k in 0...rows { let y = Double(k) / Double(rows); half.addLine(to: P(edge(side, y), y)) }
            half.addLine(to: P(side < 0 ? 0 : wide, 1))
            half.closeSubpath()
            c.fill(half, with: .color(rgb(cloth[0])))

            // Folds: one gradient, with a bright crest and a deep valley for each.
            var stops: [Gradient.Stop] = []
            let count = 120
            for k in 0...count {
                let x = Double(k) / Double(count)
                let drift = sin(t * 0.10 + x * 3) * 0.40
                let wave = sin(x * 62 + rand(1, 6) * 6 + sin(x * 11 + rand(2, 6) * 6) * 1.8 + drift)
                let fine = sin(x * 131 + rand(3, 6) * 6) * 0.22
                let crest = pow(max(0, (wave + fine) * 0.5 + 0.5), 1.7)
                let nearTear = exp(-abs(x * wide - tear) * 3.0)
                stops.append(.init(color: rgb(cloth[1]).opacity(min(1, 0.06 + crest * (0.36 + nearTear * 0.5))), location: x))
            }
            c.fill(half, with: .linearGradient(Gradient(stops: stops), startPoint: P(0, 0), endPoint: P(wide, 0.06)))
            c.fill(half, with: .linearGradient(Gradient(colors: [.clear, .black.opacity(0.55)]), startPoint: P(0, 0.15), endPoint: P(0, 1)))

            // Light catches the torn edge. A few loose threads hang from it.
            var rim = Path(), threads = Path()
            for k in 0...rows {
                let y = Double(k) / Double(rows), p = P(edge(side, y), y)
                if k == 0 { rim.move(to: p) } else { rim.addLine(to: p) }
                if y < 0.85, rand(k, side < 0 ? 7 : 8) < 0.15 {
                    let drop = rand(k, 9, 0.03...0.10), out = rand(k, 10, 0.004...0.016)
                    let sway = sin(t * 0.5 + Double(k)) * 0.004
                    threads.move(to: p)
                    threads.addCurve(to: P(edge(side, y) - side * (out + sway), y + drop),
                                     control1: P(edge(side, y) - side * out * 1.6, y + drop * 0.15),
                                     control2: P(edge(side, y) - side * out * 0.4, y + drop * 0.6))
                }
            }
            c.stroke(rim, with: .color(rgb(0xFFDFA0).opacity(0.75)), lineWidth: 0.0018 * h)
            c.stroke(threads, with: .color(rgb(cloth[0]).opacity(0.75)), lineWidth: 0.0010 * h)
        }
        var light = c
        light.blendMode = .plusLighter
        let breath = 0.9 + 0.1 * sin(t * 0.4)
        glow(&light, P(tear, 0.0), 0.75, rgb(0xFFB85C), 0.30 * breath)
        glow(&light, P(tear, 0.40), 0.40, rgb(0xFFC678), 0.14 * breath)
    }

    // MARK: Living Water — a stream parting around stones

    private func livingWater(_ c: inout GraphicsContext) {
        let water = pick([[0x0F5E6B, 0x031A22, 0xA6F0E4], [0x174F97, 0x050F2B, 0xB4DAFF], [0x2F6344, 0x07170F, 0xDDF2B4]] as [[UInt32]])
        fill(&c, [rgb(water[1]), rgb(water[0]), rgb(water[1])], from: .topLeading, to: .bottomTrailing)

        // The stream crosses the picture at a slant.
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        var stream = c
        stream.translateBy(x: center.x, y: center.y)
        stream.rotate(by: .radians(rand(0, 1, -0.34 ... -0.22)))
        stream.translateBy(x: -center.x, y: -center.y)

        let stones = (0..<3).map { i in
            (x: wide * [0.60, 0.80, 0.97][i] + rand(i, 2, -0.04...0.04),
             y: [0.36, 0.70, 0.30][i] + rand(i, 3, -0.06...0.06),
             r: [0.085, 0.125, 0.060][i] * rand(i, 4, 0.85...1.15))
        }
        let swell = rand(0, 5) * 6, count = 66, steps = 70
        var dim = Path(), bright = Path()
        for line in 0..<count {
            let base = -0.55 + (Double(line) + rand(line, 6, -0.30...0.30)) / Double(count) * 2.1
            // Each stone moves the line just far enough to pass, always on the side it
            // started on. Downstream, the water takes longer to close again.
            var shifts: [Double] = []
            func flow(_ x: Double) -> Double {
                var y = base
                for (stone, shift) in zip(stones, shifts) {
                    let dx = x - stone.x, room = stone.r * 1.12
                    let reach = dx > 0 ? 5.0 : 2.6
                    y += shift * exp(-dx * dx / (room * room * reach))
                }
                return y
            }
            for stone in stones {
                let away = flow(stone.x) - stone.y, room = stone.r * 1.12
                shifts.append((away < 0 ? -1 : 1) * ((away * away + room * room).squareRoot() - abs(away)))
            }
            var points: [CGPoint] = []
            for k in 0...steps {
                let x = -0.3 + Double(k) / Double(steps) * (wide + 0.6)
                let y = flow(x)
                // The swell moves the lines but fades out beside the stones, so none cross them.
                var calm = 0.0
                for stone in stones {
                    let dx = x - stone.x, dy = y - stone.y
                    let spread: Double = stone.r * stone.r * 5
                    calm = max(calm, exp(-(dx * dx + dy * dy) / spread))
                }
                let slow: Double = sin(x * 2.3 + base * 2.2 + swell - t * 0.25) * 0.020
                let quick: Double = sin(x * 5.1 - base * 3.1 - t * 0.4) * 0.006
                let wave = slow + quick
                points.append(P(x, y + wave * (1 - calm)))
            }
            let path = smooth(points, closed: false)
            if rand(line, 7) < 0.4 { bright.addPath(path) } else { dim.addPath(path) }
        }
        func shade(_ alpha: Double) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: [rgb(water[2]).opacity(alpha * 0.45), rgb(water[2]).opacity(alpha)]),
                            startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
        }
        stream.stroke(dim, with: shade(0.10), lineWidth: 0.0085 * h)
        stream.stroke(dim, with: shade(0.30), lineWidth: 0.0016 * h)
        stream.stroke(bright, with: shade(0.46), lineWidth: 0.0024 * h)
        // Glints carried along by the current.
        stream.stroke(bright, with: shade(0.70), style: StrokeStyle(
            lineWidth: 0.0036 * h, lineCap: .round,
            dash: [0.05 * h, 0.55 * h, 0.12 * h, 0.83 * h], dashPhase: -(t * 0.05).truncatingRemainder(dividingBy: 1.55) * h))

        for (i, stone) in stones.enumerated() {
            var outline: [CGPoint] = []
            // Worn pebbles: longer than they are tall, and never quite even.
            for k in 0..<9 {
                let a = Double(k) / 9 * 2 * .pi, r = stone.r * rand(i * 20 + k, 8, 0.84...1.08)
                outline.append(P(stone.x + cos(a) * r * 1.28, stone.y + sin(a) * r * 0.88))
            }
            let shape = smooth(outline, closed: true)
            let lit = P(stone.x - stone.r * 0.35, stone.y - stone.r * 0.5)
            stream.fill(shape.offsetBy(dx: 0.006 * h, dy: 0.010 * h), with: .color(.black.opacity(0.35)))
            stream.fill(shape, with: .radialGradient(
                Gradient(colors: [blend(water[1], water[0], 0.55), blend(water[1], water[0], 0.22), rgb(water[1])]),
                center: lit, startRadius: 0, endRadius: stone.r * 2.0 * h))
            stream.stroke(shape, with: .linearGradient(Gradient(colors: [rgb(water[2]).opacity(0.45), .clear]),
                                                       startPoint: P(stone.x, stone.y - stone.r), endPoint: P(stone.x, stone.y + stone.r * 0.2)), lineWidth: 0.002 * h)
        }
    }

    // MARK: Olive Grove

    private func oliveGrove(_ c: inout GraphicsContext) {
        let wall = pick([[0x6E4530, 0x2A1812, 0xE9A66B], [0x55562F, 0x1C1E12, 0xD9CF84], [0x4B3B5C, 0x17121F, 0xD9A0A8]] as [[UInt32]])
        fill(&c, [rgb(wall[1]), rgb(wall[0]), rgb(wall[1])], from: .topLeading, to: .bottomTrailing)
        // Late sun through a doorway.
        var sun = Path()
        let lean = rand(0, 1, 0.16...0.30)
        sun.addLines([P(wide * 0.50 + lean, -0.05), P(wide * 1.02 + lean, -0.05), P(wide * 1.02 - lean, 1.05), P(wide * 0.50 - lean, 1.05)])
        sun.closeSubpath()
        for (grow, alpha) in [(0.05, 0.05), (0.03, 0.06), (0.012, 0.08), (0.0, 0.18)] {
            c.fill(sun, with: .color(rgb(wall[2]).opacity(alpha)))
            c.stroke(sun, with: .color(rgb(wall[2]).opacity(alpha * 0.8)), lineWidth: grow * h)
        }
        // Branch shadows: soft ones far from the wall, sharp ones close to it.
        for layer in 0..<2 {
            let isNear = layer == 1
            var shadow = Path()
            for b in 0..<(isNear ? 5 : 6) {
                let key = layer * 100 + b
                let sway = sin(t * rand(key, 2, 0.25...0.45) + Double(key)) * (isNear ? 0.030 : 0.022)
                var p = (x: wide * rand(key, 3, 0.72...1.10), y: rand(key, 4, -0.15...0.30) + Double(b) * 0.10)
                var angle = .pi * rand(key, 5, 0.80...0.98) - Double(b) * 0.04 + sway
                let steps = 15, length = rand(key, 6, 0.048...0.064)
                var stem = [P(p.x, p.y)]
                for k in 0..<steps {
                    angle += rand(key * 50 + k, 7, -0.10...0.055) + sway * 0.12
                    p.x += cos(angle) * length
                    p.y += sin(angle) * length
                    let joint = P(p.x, p.y)
                    stem.append(joint)
                    let shrink = 1 - Double(k) / Double(steps) * 0.45
                    for side in [-1.0, 1.0] where rand(key * 50 + k, side < 0 ? 8 : 9) < 0.88 {
                        let turn = angle + side * rand(key * 50 + k, side < 0 ? 10 : 11, 0.45...0.95) + sway
                        addLeaf(&shadow, joint, turn, rand(key * 50 + k, side < 0 ? 12 : 13, 0.065...0.105) * shrink, 0.017 * shrink)
                    }
                    if rand(key * 50 + k, 14) < 0.22 {
                        let r = 0.0105 * h
                        shadow.addEllipse(in: CGRect(x: joint.x - r * 0.8, y: joint.y + r * 0.6, width: r * 1.6, height: r * 2.2))
                    }
                }
                shadow.addPath(smooth(stem, closed: false).strokedPath(StrokeStyle(lineWidth: 0.0045 * h, lineCap: .round)))
            }
            let tone = rgb(wall[1])
            if isNear {
                c.fill(shadow, with: .color(tone.opacity(0.74)))
            } else {
                for k in 0..<6 {
                    let a = Double(k) / 6 * 2 * .pi
                    c.fill(shadow.offsetBy(dx: cos(a) * 0.007 * h, dy: sin(a) * 0.007 * h), with: .color(tone.opacity(0.11)))
                }
            }
        }
        // Plaster grain.
        var grain = Path()
        for i in 0..<420 {
            let r = rand(i, 15, 0.0006...0.0018) * h
            grain.addEllipse(in: CGRect(x: rand(i, 16) * size.width, y: rand(i, 17) * size.height, width: r * 2, height: r * 2))
        }
        c.fill(grain, with: .color(.black.opacity(0.22)))
    }

    // MARK: Indigo Cloth

    private func indigoCloth(_ c: inout GraphicsContext) {
        let dye = pick([[0x1B2F6B, 0x0A1233, 0xC9D8F5], [0x7A2320, 0x2B0A0C, 0xF3CDB8], [0x4A3020, 0x1A0F0A, 0xE8D2B0]] as [[UInt32]])
        fill(&c, [rgb(dye[0]), rgb(dye[1])], from: .topLeading, to: .bottomTrailing)
        for i in 0..<9 {
            glow(&c, P(rand(i, 1) * wide, rand(i, 2)), rand(i, 3, 0.22...0.5), rgb(i % 2 == 0 ? dye[0] : dye[1]), 0.55)
        }
        // Each square is tied, dotted or combed by hand, so no two come out alike.
        let cell = 0.25
        var dots = Path(), faint = Path(), lines = Path()
        func dot(_ path: inout Path, _ x: Double, _ y: Double, _ r: Double) {
            path.addEllipse(in: CGRect(x: (x - r) * h, y: (y - r) * h, width: r * 2 * h, height: r * 2 * h))
        }
        for row in 0..<4 {
            for col in 0...Int(wide / cell) {
                let key = row * 40 + col
                let cx = (Double(col) + 0.5) * cell + rand(key, 4, -0.004...0.004), cy = (Double(row) + 0.5) * cell + rand(key, 5, -0.004...0.004)
                let motif = Int(rand(key, 6) * 4.999)
                func wobble(_ k: Int) -> Double { rand(key * 400 + k, 7, -0.0026...0.0026) }
                switch motif {
                case 0: // rings
                    for ring in 1...5 {
                        let radius = Double(ring) * 0.020, count = ring * 9
                        for k in 0..<count {
                            let a = Double(k) / Double(count) * 2 * .pi + Double(ring) * 0.2, n = ring * 60 + k
                            dot(&dots, cx + cos(a) * radius + wobble(n), cy + sin(a) * radius + wobble(n + 1), 0.0030 + wobble(n + 2) * 0.4)
                        }
                    }
                case 1: // sun
                    for ray in 0..<14 {
                        let a = Double(ray) / 14 * 2 * .pi
                        for k in 0..<5 {
                            let radius = 0.036 + Double(k) * 0.0155, n = ray * 8 + k
                            dot(&dots, cx + cos(a) * radius + wobble(n), cy + sin(a) * radius + wobble(n + 1), 0.0052 - Double(k) * 0.0007)
                        }
                    }
                    dot(&faint, cx, cy, 0.022)
                case 2: // combed waves
                    for line in 0..<7 {
                        var points: [CGPoint] = []
                        for k in 0...12 {
                            let x = cx - 0.105 + Double(k) * 0.0175
                            points.append(P(x, cy - 0.084 + Double(line) * 0.028 + sin(Double(k) * 1.05 + rand(key, 8) * 6) * 0.010 + wobble(line * 20 + k)))
                        }
                        lines.addPath(smooth(points, closed: false))
                    }
                case 3: // seeds
                    for gx in 0..<7 {
                        for gy in 0..<7 where (gx + gy) % 2 == 0 {
                            let n = gx * 10 + gy
                            let p = P(cx - 0.090 + Double(gx) * 0.030 + wobble(n), cy - 0.090 + Double(gy) * 0.030 + wobble(n + 1))
                            addLeaf(&dots, p, (gx % 2 == 0 ? 0.78 : 2.36) + wobble(n) * 40, 0.024, 0.008)
                        }
                    }
                default: // nested diamonds
                    for ring in 1...4 {
                        let radius = Double(ring) * 0.026
                        for k in 0..<(ring * 8) {
                            let u = Double(k) / Double(ring * 8) * 4, side = Int(u), f = u - Double(side), n = ring * 60 + k
                            let corners = [(0.0, -1.0), (1.0, 0.0), (0.0, 1.0), (-1.0, 0.0), (0.0, -1.0)]
                            let x = corners[side].0 + (corners[side + 1].0 - corners[side].0) * f
                            let y = corners[side].1 + (corners[side + 1].1 - corners[side].1) * f
                            dot(&dots, cx + x * radius + wobble(n), cy + y * radius + wobble(n + 1), 0.0034)
                        }
                    }
                }
                // The line between squares, stitched.
                for k in 0..<10 {
                    let d = (Double(k) + 0.5) / 10 * cell
                    dot(&faint, Double(col) * cell + wobble(300 + k), Double(row) * cell + d, 0.0021)
                    dot(&faint, Double(col) * cell + d, Double(row) * cell + wobble(320 + k), 0.0021)
                }
            }
        }
        // A slow light passes over the cloth.
        let sweep = 0.5 + 0.5 * sin(t * 0.07)
        func light(_ low: Double, _ high: Double) -> GraphicsContext.Shading {
            .radialGradient(Gradient(colors: [rgb(dye[2]).opacity(high), rgb(dye[2]).opacity(low)]),
                            center: CGPoint(x: size.width * (0.25 + sweep * 0.6), y: size.height * 0.2), startRadius: 0, endRadius: size.width * 0.75)
        }
        c.fill(dots, with: light(0.14, 0.60))
        c.fill(faint, with: light(0.10, 0.42))
        c.stroke(lines, with: light(0.14, 0.55), style: StrokeStyle(lineWidth: 0.0036 * h, lineCap: .round))
        // Darker in the middle, behind the words.
        c.fill(frame, with: .radialGradient(Gradient(colors: [rgb(dye[1]).opacity(0.86), rgb(dye[1]).opacity(0.70), rgb(dye[1]).opacity(0)]),
                                            center: CGPoint(x: size.width / 2, y: size.height / 2), startRadius: 0, endRadius: size.width * 0.56))
    }

    // MARK: The Heavens

    private func heavens(_ c: inout GraphicsContext) {
        let sky = pick([[0x0B1638, 0x03050F, 0xE2B866], [0x2A1A10, 0x0A0604, 0xE9A667], [0x06302B, 0x020E0D, 0xE6D08A]] as [[UInt32]])
        fill(&c, [rgb(sky[1]), rgb(sky[0]), rgb(sky[1])], from: .bottomLeading, to: .topTrailing)
        for i in 0..<230 {
            let twinkle = 0.45 + 0.55 * sin(t * rand(i, 1, 0.3...1.2) + Double(i))
            let r = pow(rand(i, 2), 4) * 0.0028 + 0.0007
            let p = P(rand(i, 3) * wide, rand(i, 4))
            c.fill(Path(ellipseIn: CGRect(x: p.x - r * h, y: p.y - r * h, width: r * 2 * h, height: r * 2 * h)),
                   with: .color(.white.opacity(max(0.08, twinkle) * rand(i, 5, 0.25...0.85))))
        }
        let brass = rgb(sky[2])
        let center = P(wide * rand(0, 6, 0.74...0.84), rand(0, 7, 0.40...0.60))
        glow(&c, center, 0.95, brass, 0.20)

        func circle(_ radius: Double) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius * h, y: center.y - radius * h, width: radius * 2 * h, height: radius * 2 * h))
        }
        var radius = 0.13
        for ring in 0..<7 {
            radius += rand(ring, 8, 0.055...0.115)
            let turn = t * rand(ring, 9, 0.006...0.024) * (ring % 2 == 0 ? 1 : -1) + rand(ring, 10) * 6.28
            let fade = 1 - Double(ring) * 0.085
            c.stroke(circle(radius), with: .color(brass.opacity(0.55 * fade)), lineWidth: 0.0017 * h)

            var turned = c
            turned.translateBy(x: center.x, y: center.y)
            turned.rotate(by: .radians(turn))
            turned.translateBy(x: -center.x, y: -center.y)
            // Engraved marks: every ring is divided differently.
            let divisions = [24, 36, 48, 60, 72, 90, 120][Int(rand(ring, 11) * 6.999)]
            var marks = Path()
            for k in 0..<divisions {
                let a = Double(k) / Double(divisions) * 2 * .pi
                let long = k % 6 == 0 ? 0.024 : 0.011
                marks.move(to: CGPoint(x: center.x + cos(a) * radius * h, y: center.y + sin(a) * radius * h))
                marks.addLine(to: CGPoint(x: center.x + cos(a) * (radius + long) * h, y: center.y + sin(a) * (radius + long) * h))
            }
            turned.stroke(marks, with: .color(brass.opacity(0.62 * fade)), lineWidth: 0.0014 * h)
            if ring % 2 == 1 {
                turned.stroke(circle(radius + 0.030), with: .color(brass.opacity(0.35 * fade)), lineWidth: 0.0012 * h)
                // A tilted orbit crossing the rings.
                var orbit = turned
                orbit.translateBy(x: center.x, y: center.y)
                orbit.scaleBy(x: 1, y: rand(ring, 12, 0.22...0.60))
                orbit.translateBy(x: -center.x, y: -center.y)
                orbit.stroke(circle(radius + 0.16), with: .color(brass.opacity(0.42 * fade)), lineWidth: 0.0015 * h)
            }
            let body = CGPoint(x: center.x + cos(turn * 3) * radius * h, y: center.y + sin(turn * 3) * radius * h)
            let r = rand(ring, 13, 0.006...0.015) * h
            glow(&c, body, 0.055, brass, 0.6)
            c.fill(Path(ellipseIn: CGRect(x: body.x - r, y: body.y - r, width: r * 2, height: r * 2)), with: .radialGradient(
                Gradient(colors: [rgb(0xFFF6DC), brass]), center: CGPoint(x: body.x - r * 0.4, y: body.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
        }
        // The morning star at the centre.
        var star = Path()
        for k in 0..<16 {
            let a = Double(k) / 16 * 2 * .pi - .pi / 2
            let reach = k % 2 == 1 ? 0.018 : (k % 4 == 0 ? 0.105 : 0.056)
            let p = CGPoint(x: center.x + cos(a) * reach * h, y: center.y + sin(a) * reach * h)
            if k == 0 { star.move(to: p) } else { star.addLine(to: p) }
        }
        star.closeSubpath()
        glow(&c, center, 0.24, rgb(0xFFF0C4), 0.6 + 0.08 * sin(t * 0.5))
        c.fill(star, with: .radialGradient(Gradient(colors: [.white, brass]), center: center, startRadius: 0, endRadius: 0.11 * h))
    }

    // MARK: Harvest

    private func harvest(_ c: inout GraphicsContext) {
        let field = pick([[0x2A1508, 0xB5651D, 0xFFD27A], [0x2A1020, 0xB0506A, 0xFFC7B0], [0x0A1424, 0x3E5F88, 0xD6E6FF]] as [[UInt32]])
        fill(&c, [rgb(field[0]), blend(field[0], field[1], 0.25), blend(field[0], field[1], 0.8)])
        let sun = P(wide * rand(0, 1, 0.25...0.75), 0.80)
        glow(&c, sun, 0.95, rgb(field[2]), 0.42)
        glow(&c, sun, 0.34, rgb(field[2]), 0.75)

        let gust = sin(t * 0.22) * 0.5 + sin(t * 0.13 + 2) * 0.5
        for layer in 0..<3 {
            let near = Double(layer) / 2
            let count = [64, 46, 26][layer]
            var stems = Path(), grain = Path(), beards = Path()
            for i in 0..<count {
                let key = layer * 1000 + i
                let x = (Double(i) + rand(key, 2, -0.45...0.45)) / Double(count - 1) * (wide + 0.2) - 0.1
                let height = [0.30, 0.37, 0.44][layer] * rand(key, 3, 0.74...1.10)
                let bend = rand(key, 4, -0.035...0.075) + (gust * 0.030 + sin(t * 0.9 + x * 4 + Double(i)) * 0.008) * (0.6 + near)
                let base = P(x, 1.03), top = P(x + bend, 1.03 - height)
                let control = P(x, 1.03 - height * 0.62)
                stems.move(to: base)
                stems.addQuadCurve(to: top, control: control)

                // The ear follows the bend of its stem, nodding further with its own weight.
                let scale = 0.62 + near * 0.55
                var angle = atan2(top.y - control.y, top.x - control.x), p = top
                for k in 0..<9 {
                    angle += (bend >= 0 ? 1 : -1) * 0.035
                    let step = 0.0125 * scale * h
                    p = CGPoint(x: p.x + cos(angle) * step, y: p.y + sin(angle) * step)
                    let size = (k < 2 || k > 7 ? 0.80 : 1.0) * scale
                    for side in [-1.0, 1.0] {
                        addLeaf(&grain, p, angle + side * 0.46, 0.027 * size, 0.0095 * size)
                        if k > 2, (k + i) % 2 == 0 {
                            let a = angle + side * 0.24, reach = 0.068 * scale * h
                            beards.move(to: p)
                            beards.addLine(to: CGPoint(x: p.x + cos(a) * reach, y: p.y + sin(a) * reach))
                        }
                    }
                }
                addLeaf(&grain, p, angle, 0.026 * scale, 0.009 * scale)
                if rand(key, 5) < 0.30 { // a long dry leaf: up from the stem, then drooping over
                    let side = rand(key, 6) < 0.5 ? -1.0 : 1.0, reach = rand(key, 11, 0.07...0.12) * scale
                    let y = 1.03 - height * rand(key, 12, 0.30...0.50), rise = reach * rand(key, 13, 0.7...1.1)
                    let root = P(x + bend * 0.15, y), tip = P(x + bend * 0.15 + side * reach, y - rise * 0.35)
                    grain.move(to: root)
                    grain.addQuadCurve(to: tip, control: P(x + side * reach * 0.45, y - rise * 1.55))
                    grain.addQuadCurve(to: root, control: P(x + side * reach * 0.40, y - rise * 1.25))
                }
            }
            // Far stalks glow with the light behind them; near ones are almost silhouettes.
            let lit = [0.75, 0.50, 0.16][layer]
            func shade(_ extra: Double) -> GraphicsContext.Shading {
                .radialGradient(Gradient(colors: [blend(field[0], field[2], min(1, lit + extra)), blend(field[0], field[1], min(1, lit * 0.8 + extra * 0.5)), rgb(field[0])]),
                                center: sun, startRadius: 0, endRadius: wide * 0.72 * h)
            }
            c.stroke(beards, with: shade(0.10), lineWidth: (0.0010 + near * 0.0006) * h)
            c.stroke(stems, with: shade(0), style: StrokeStyle(lineWidth: (0.0026 + near * 0.0026) * h, lineCap: .round))
            c.fill(grain, with: shade(0.06))
        }
        // Chaff on the breeze.
        for i in 0..<34 {
            let drift = (rand(i, 7) + t * rand(i, 8, 0.004...0.012)).truncatingRemainder(dividingBy: 1)
            let y = 0.92 - rand(i, 9) * 0.55 + sin(t * 0.4 + Double(i)) * 0.015
            glow(&c, P(drift * wide, y), rand(i, 10, 0.003...0.008), rgb(field[2]), 0.65 * sin(drift * .pi))
        }
    }

    private func blend(_ a: UInt32, _ b: UInt32, _ amount: Double) -> Color {
        func mix(_ shift: UInt32) -> Double {
            (Double(a >> shift & 255) * (1 - amount) + Double(b >> shift & 255) * amount) / 255
        }
        return Color(red: mix(16), green: mix(8), blue: mix(0))
    }
}
