import Foundation
import SwiftUI
import CoreImage

/// Where a graphic sits on the Program frame.
public enum GraphicPosition: String, Codable, CaseIterable, Sendable {
    case topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight
    
    var alignment: Alignment {
        switch self {
        case .topLeft: return .topLeading
        case .top: return .top
        case .topRight: return .topTrailing
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        case .bottomLeft: return .bottomLeading
        case .bottom: return .bottom
        case .bottomRight: return .bottomTrailing
        }
    }
}

/// A reusable on-air graphic: a name lower third, or an image such as a logo bug or watermark.
public struct Graphic: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        /// Name / title strap, e.g. "Pastor John Smith" / "Senior Pastor".
        case lowerThird(title: String, subtitle: String)
        /// A PNG (transparency kept) or other image file.
        case image(URL)
        /// A QR code people can scan from their seats or at home: giving, connect card, notes.
        case qr(link: String, caption: String)
    }

    /// For the list and the editor.
    public var symbol: String {
        switch kind {
        case .lowerThird: return "rectangle.bottomthird.inset.filled"
        case .image: return "photo"
        case .qr: return "qrcode"
        }
    }
    
    public var id: UUID
    public var name: String
    public var kind: Kind
    public var position: GraphicPosition
    /// Size as a fraction of the frame width (images) or a text scale (lower thirds), 0.1...1.5.
    public var size: Double
    /// 0...1
    public var opacity: Double
    /// Switches itself off after this many seconds (nil = stays on).
    public var autoOffSeconds: Int?
    /// Not saved: graphics always load off air.
    public var isOnAir: Bool = false
    
    enum CodingKeys: String, CodingKey { case id, name, kind, position, size, opacity, autoOffSeconds }
    
    public init(id: UUID = UUID(), name: String, kind: Kind, position: GraphicPosition,
                size: Double, opacity: Double = 1, autoOffSeconds: Int? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.position = position
        self.size = size
        self.opacity = opacity
        self.autoOffSeconds = autoOffSeconds
    }
    
    public static func newLowerThird() -> Graphic {
        Graphic(name: "Name Strap", kind: .lowerThird(title: "Pastor John Smith", subtitle: "Senior Pastor"),
                position: .bottomLeft, size: 1, autoOffSeconds: 8)
    }
    
    public static func newQR() -> Graphic {
        Graphic(name: "Giving QR", kind: .qr(link: "", caption: "Scan to give"), position: .bottomRight, size: 0.16)
    }

    public static func newImage(_ url: URL) -> Graphic {
        Graphic(name: url.deletingPathExtension().lastPathComponent, kind: .image(url), position: .topRight, size: 0.12, opacity: 0.9)
    }
}

/// Draws every on-air graphic over a frame. Sizes are fractions of the frame, so the
/// Program monitor, recording and stream all match.
public struct GraphicsLayer: View {
    public var graphics: [Graphic]
    
    public init(graphics: [Graphic]) { self.graphics = graphics }
    
    public var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(graphics.filter(\.isOnAir)) { graphic in
                    GraphicView(graphic: graphic, frame: geo.size)
                        .padding(.horizontal, geo.size.width * 0.04)
                        .padding(.vertical, geo.size.height * 0.06)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: graphic.position.alignment)
                        .opacity(graphic.opacity)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct GraphicView: View {
    let graphic: Graphic
    let frame: CGSize
    
    var body: some View {
        let h = frame.height * graphic.size
        switch graphic.kind {
        case .lowerThird(let title, let subtitle):
            HStack(spacing: 0) {
                Rectangle().fill(OutputColors.accent).frame(width: max(2, h * 0.008))
                VStack(alignment: .leading, spacing: h * 0.006) {
                    Text(title)
                        .font(.system(size: h * 0.048, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: h * 0.03, weight: .medium))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, h * 0.028)
                .padding(.vertical, h * 0.018)
            }
            .fixedSize()
            .background(Color.black.opacity(0.82))
            .clipShape(RoundedRectangle(cornerRadius: h * 0.006))
        case .image(let url):
            if let image = MediaImageCache.image(at: url) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: frame.width * graphic.size)
            }
        case .qr(let link, let caption):
            if let code = QRCode.image(link) {
                let side = frame.width * graphic.size
                VStack(spacing: side * 0.05) {
                    Image(decorative: code, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: side, height: side)
                    if !caption.isEmpty {
                        Text(caption)
                            .font(.system(size: max(10, side * 0.11), weight: .semibold))
                            .foregroundColor(.black)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
                .padding(side * 0.07)
                .frame(width: side * 1.14)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.04))
            }
        }
    }
}

/// QR codes, made on this Mac. White modules around a dark code, with the quiet zone
/// handled by the white card the graphic sits on.
public enum QRCode {
    nonisolated(unsafe) private static var cache: [String: CGImage] = [:]
    private static let lock = NSLock()

    /// nil when the text is empty or too long for a QR code.
    public static func image(_ text: String) -> CGImage? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let hit = lock.withLock({ cache[text] }) { return hit }
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        // M: survives a little blur or glare on a projected screen.
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        // Removes the generator's own margin, then scales each module to a crisp 16-pixel block
        // so the edges stay sharp however the graphic is sized.
        let cropped = output.cropped(to: output.extent.insetBy(dx: 1, dy: 1))
        let scaled = cropped.samplingNearest().transformed(by: CGAffineTransform(scaleX: 16, y: 16))
        guard let image = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        lock.withLock { cache[text] = image }
        return image
    }
}
