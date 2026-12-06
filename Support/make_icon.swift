// Draws the AetherCast app icon (1024×1024 PNG). Run: swift Support/make_icon.swift <out.png>
// A folded "A": one white plane, one grey, on the app's own black (#060606).
import AppKit
import CoreGraphics

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func gray(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
    let v = CGFloat(value) / 255
    return CGColor(srgbRed: v, green: v, blue: v, alpha: alpha)
}
func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}
func plane(_ points: [(CGFloat, CGFloat)], _ color: CGColor) {
    ctx.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
    ctx.closePath()
    ctx.setFillColor(color)
    ctx.fillPath()
}

// macOS icon grid: 824pt body inside a 1024 canvas, 185pt corners.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: gray(0, 0.35))
ctx.addPath(rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 185))
ctx.setFillColor(gray(0x06))
ctx.fillPath()
ctx.restoreGState()

plane([(512, 752), (512, 548), (376, 290), (260, 290)], gray(0xFF))
plane([(512, 752), (764, 290), (648, 290), (512, 548)], gray(0x8E))

// A fine edge, so the black shape still shows on a dark Dock.
ctx.addPath(rounded(CGRect(x: 102, y: 102, width: 820, height: 820), 183))
ctx.setStrokeColor(gray(0xFF, 0.12))
ctx.setLineWidth(4)
ctx.strokePath()

let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
