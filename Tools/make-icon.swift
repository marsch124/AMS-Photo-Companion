import AppKit
import CoreGraphics

// Draws the app icon: a flat Kodak-yellow tile with a thin black hand-drawn iPad at the back (showing a sun and a hill)
// and an iPhone with its lens in front — 24-point grid, one thin 0.9 stroke (his ask, 0.2), round ends, no fill.
// Run from the repo:  swift Tools/make-icon.swift   (writes App/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png)
let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// #FABA17 Kodak yellow (0.2, his pick "3"), the same by day and night; opaque (TestFlight refuses transparency).
ctx.setFillColor(CGColor(red: 0.98, green: 0.73, blue: 0.09, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
let share: CGFloat = 0.64, s = CGFloat(size) * share / 24, off = (CGFloat(size) - 24 * s) / 2
// Flip so the 24 grid reads top-down like an SVG.
ctx.translateBy(x: off, y: CGFloat(size) - off)
ctx.scaleBy(x: s, y: -s)
ctx.setStrokeColor(CGColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1))
ctx.setLineWidth(0.9)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
let bg = CGColor(red: 0.98, green: 0.73, blue: 0.09, alpha: 1)
func roundRect(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
// The iPad, lying sideways, at the back: its screen shows the picture (a sun and a hill).
let pad = CGRect(x: 4.2, y: 4.2, width: 17.6, height: 12.6)
ctx.addPath(roundRect(pad, 2.2)); ctx.strokePath()
ctx.addEllipse(in: CGRect(x: 15.2, y: 6.8, width: 2.6, height: 2.6)); ctx.strokePath()
let hill = CGMutablePath()
hill.move(to: CGPoint(x: 10.5, y: 13.6))
hill.addQuadCurve(to: CGPoint(x: 18.8, y: 12.4), control: CGPoint(x: 14.6, y: 9.6))
ctx.addPath(hill); ctx.strokePath()
// The iPhone in front, standing: filled with the tile colour so the iPad's lines stop behind it.
let phone = roundRect(CGRect(x: 2.2, y: 9.2, width: 7.4, height: 12.6), 1.8)
ctx.addPath(phone); ctx.setFillColor(bg); ctx.fillPath()
ctx.addPath(phone); ctx.strokePath()
// Its camera lens.
ctx.addEllipse(in: CGRect(x: 4.3, y: 13.0, width: 3.2, height: 3.2)); ctx.strokePath()
let img = ctx.makeImage()!
let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png")
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: out)
print("wrote", out.path)
