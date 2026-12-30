// Renders the echo app icon: full-bleed lime with the ink waveform, at 1024×1024.
//
//   swift Scripts/MakeAppIcon.swift Echo/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
//
// Drawn with CoreGraphics so the icon is the same geometry as `VectorIconView.brandWave`.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    FileHandle.standardError.write("usage: swift MakeAppIcon.swift <output.png>\n".data(using: .utf8)!)
    exit(1)
}
let output = URL(fileURLWithPath: arguments[1])

// Design tokens (see Echo/Design/DesignTokens.swift)
let ink = CGColor(srgbRed: 10 / 255, green: 20 / 255, blue: 22 / 255, alpha: 1)
let lime = CGColor(srgbRed: 213 / 255, green: 243 / 255, blue: 107 / 255, alpha: 1)

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

// Background: the lime brand colour fills the canvas edge to edge. iOS applies its
// own rounded-corner mask, so no rounded rectangle needs to be drawn here.
context.setFillColor(lime)
context.fill(CGRect(x: 0, y: 0, width: size, height: size))

// Waveform — the brand path in a 20×20 box, scaled to ~72 % of the canvas
let iconSide: CGFloat = 1024 * 0.72
let scale = iconSide / 20
let originX = (1024 - iconSide) / 2
let originY = (1024 - iconSide) / 2
let strokes: [(CGPoint, CGPoint)] = [
    (CGPoint(x: 3, y: 10), CGPoint(x: 4.4, y: 10)),
    (CGPoint(x: 7, y: 6.2), CGPoint(x: 7, y: 13.8)),
    (CGPoint(x: 10.5, y: 3.6), CGPoint(x: 10.5, y: 16.4)),
    (CGPoint(x: 14, y: 6.8), CGPoint(x: 14, y: 13.2)),
    (CGPoint(x: 17, y: 9.2), CGPoint(x: 17, y: 10.8)),
]
context.setStrokeColor(ink)
context.setLineWidth(1.9 * scale)
context.setLineCap(.round)
for (from, to) in strokes {
    // CoreGraphics is y-up; the SVG path is symmetric so only the flip matters.
    context.move(to: CGPoint(x: originX + from.x * scale, y: originY + (20 - from.y) * scale))
    context.addLine(to: CGPoint(x: originX + to.x * scale, y: originY + (20 - to.y) * scale))
}
context.strokePath()

guard let image = context.makeImage() else {
    FileHandle.standardError.write("could not render image\n".data(using: .utf8)!)
    exit(1)
}
try? FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    FileHandle.standardError.write("could not open output\n".data(using: .utf8)!)
    exit(1)
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else {
    FileHandle.standardError.write("could not write output\n".data(using: .utf8)!)
    exit(1)
}
print("wrote \(output.path)")
