import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let width = 1024
let height = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
// Use noneSkipLast so the PNG is opaque RGB without alpha channel (required by App Store / actool best practice)
guard let ctx = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: width * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else {
    fatalError("Failed to create CGContext")
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

// Deep indigo-slate gradient background
let gradColors = [
    CGColor(red: 0.08, green: 0.12, blue: 0.25, alpha: 1.0),
    CGColor(red: 0.17, green: 0.30, blue: 0.72, alpha: 1.0)
] as CFArray
let locations: [CGFloat] = [0.0, 1.0]
if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: locations) {
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: 1024),
        end: CGPoint(x: 1024, y: 0),
        options: []
    )
}

// Subtle heatmap/calendar grid squares in background
ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.06))
let cellSize: CGFloat = 110
let gap: CGFloat = 24
let gridStart: CGFloat = 185
for row in 0..<5 {
    for col in 0..<5 {
        if (row == 0 || row == 4) && (col == 0 || col == 4) { continue }
        let rect = CGRect(
            x: gridStart + CGFloat(col) * (cellSize + gap),
            y: gridStart + CGFloat(row) * (cellSize + gap),
            width: cellSize,
            height: cellSize
        )
        let path = CGPath(roundedRect: rect, cornerWidth: 24, cornerHeight: 24, transform: nil)
        ctx.addPath(path)
        ctx.fillPath()
    }
}

// Outer track ring
let center = CGPoint(x: 512, y: 512)
let radius: CGFloat = 290
ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.18))
ctx.setLineWidth(64)
ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// Active focus progress arc (bright sky-white to cyan-blue)
ctx.setStrokeColor(CGColor(red: 0.52, green: 0.84, blue: 1.0, alpha: 1.0))
ctx.setLineWidth(64)
ctx.setLineCap(.round)
ctx.addArc(center: center, radius: radius, startAngle: .pi * 0.5, endAngle: -.pi * 0.85, clockwise: true)
ctx.strokePath()

// Center checkmark / flow wave accent
let checkPath = CGMutablePath()
checkPath.move(to: CGPoint(x: 398, y: 510))
checkPath.addLine(to: CGPoint(x: 482, y: 426))
checkPath.addLine(to: CGPoint(x: 636, y: 588))
// Flip Y mental check: CGContext origin is bottom-left!
// Let's draw an upright checkmark in bottom-left coordinates:
// Left tip (396, 514) -> bottom vertex (480, 430) -> top-right tip (636, 594)
ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
ctx.setLineWidth(58)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.addPath(checkPath)
ctx.strokePath()

// Warm coral focus dot at top-right of ring
ctx.setFillColor(CGColor(red: 0.96, green: 0.44, blue: 0.36, alpha: 1.0))
ctx.fillEllipse(in: CGRect(x: 690, y: 690, width: 76, height: 76))

guard let cgImage = ctx.makeImage() else {
    fatalError("Failed to create CGImage")
}

let outPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Flow/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
let outURL = URL(fileURLWithPath: outPath)

guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Failed to create PNG destination")
}
CGImageDestinationAddImage(dest, cgImage, nil)
guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed to write PNG")
}
print("Generated 1024x1024 AppIcon.png at \(outURL.path)")
