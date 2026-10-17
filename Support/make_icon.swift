// Draws the AetherCast app icon (1024×1024 PNG). Run: swift Support/make_icon.swift <out.png>
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil) }

// macOS icon grid: 824pt body inside 1024 canvas, ~185pt corner radius
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0, 0, 0, 0.45))
ctx.addPath(rounded(body, 185)); ctx.setFillColor(color(0.08, 0.09, 0.12)); ctx.fillPath()
ctx.restoreGState()

// Body gradient: deep slate to near-black
ctx.saveGState()
ctx.addPath(rounded(body, 185)); ctx.clip()
let bg = CGGradient(colorsSpace: space, colors: [color(0.17, 0.20, 0.28), color(0.06, 0.07, 0.10)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// Soft warm glow from the top, like stage light
let glow = CGGradient(colorsSpace: space, colors: [color(1, 0.82, 0.5, 0.28), color(1, 0.82, 0.5, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 940), startRadius: 0, endCenter: CGPoint(x: 512, y: 940), endRadius: 560, options: [])
ctx.restoreGState()

// Screen (16:9)
let screen = CGRect(x: 192, y: 330, width: 640, height: 360)
ctx.saveGState()
ctx.addPath(rounded(screen, 34)); ctx.clip()
let sky = CGGradient(colorsSpace: space, colors: [color(0.98, 0.70, 0.38), color(0.55, 0.30, 0.55), color(0.16, 0.14, 0.32)] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(sky, start: CGPoint(x: 512, y: 330), end: CGPoint(x: 512, y: 690), options: [])
// Lower-third bar with two "lines of text"
ctx.setFillColor(color(0, 0, 0, 0.55)); ctx.fill(CGRect(x: 222, y: 362, width: 430, height: 96))
ctx.setFillColor(color(1, 1, 1, 1)); ctx.fill(CGRect(x: 222, y: 362, width: 10, height: 96))
ctx.addPath(rounded(CGRect(x: 254, y: 414, width: 300, height: 20), 10)); ctx.setFillColor(color(1, 1, 1, 0.95)); ctx.fillPath()
ctx.addPath(rounded(CGRect(x: 254, y: 382, width: 190, height: 14), 7)); ctx.setFillColor(color(1, 1, 1, 0.6)); ctx.fillPath()
ctx.restoreGState()
ctx.addPath(rounded(screen, 34)); ctx.setStrokeColor(color(1, 1, 1, 0.9)); ctx.setLineWidth(14); ctx.strokePath()

// Stand
ctx.setFillColor(color(1, 1, 1, 0.9))
ctx.fill(CGRect(x: 487, y: 252, width: 50, height: 70))
ctx.addPath(rounded(CGRect(x: 392, y: 228, width: 240, height: 30), 15)); ctx.fillPath()

// Red "live" tally light
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 30, color: color(1, 0.2, 0.2, 0.9))
ctx.addEllipse(in: CGRect(x: 744, y: 726, width: 92, height: 92)); ctx.setFillColor(color(0.93, 0.17, 0.17)); ctx.fillPath()
ctx.restoreGState()
ctx.addEllipse(in: CGRect(x: 770, y: 768, width: 30, height: 30)); ctx.setFillColor(color(1, 1, 1, 0.45)); ctx.fillPath()

let image = ctx.makeImage()!
let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
