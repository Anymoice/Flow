import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let size = 1024

func drawFlowMonochromeGlyph(
    in ctx: CGContext,
    isDark: Bool,
    isGrayscale: Bool
) {
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    if isGrayscale {
        let graySpace = CGColorSpaceCreateDeviceGray()
        let bgColors = [
            CGColor(gray: 0.06, alpha: 1.0),
            CGColor(gray: 0.0, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: graySpace, colors: bgColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
        }
    } else {
        let rgbSpace = CGColorSpaceCreateDeviceRGB()
        let bgColors: [CGColor] = isDark
            ? [
                CGColor(red: 0.085, green: 0.085, blue: 0.098, alpha: 1.0),
                CGColor(red: 0.032, green: 0.032, blue: 0.038, alpha: 1.0)
            ]
            : [
                CGColor(red: 0.992, green: 0.992, blue: 0.995, alpha: 1.0),
                CGColor(red: 0.935, green: 0.935, blue: 0.945, alpha: 1.0)
            ]
        if let grad = CGGradient(colorsSpace: rgbSpace, colors: bgColors as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])
        }
    }

    let fgColor: CGColor
    let subtleStroke: CGColor
    let faintTrack: CGColor

    if isGrayscale {
        fgColor = CGColor(gray: 1.0, alpha: 1.0)
        subtleStroke = CGColor(gray: 0.24, alpha: 1.0)
        faintTrack = CGColor(gray: 0.16, alpha: 1.0)
    } else if isDark {
        fgColor = CGColor(red: 0.975, green: 0.975, blue: 0.982, alpha: 1.0)
        subtleStroke = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.15)
        faintTrack = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.10)
    } else {
        fgColor = CGColor(red: 0.055, green: 0.055, blue: 0.065, alpha: 1.0)
        subtleStroke = CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.12)
        faintTrack = CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.07)
    }

    let center = CGPoint(x: 512, y: 512)

    // Outer architectural chronograph bezel hairline ring
    let outerRadius: CGFloat = 382
    ctx.setStrokeColor(subtleStroke)
    ctx.setLineWidth(4)
    ctx.addArc(center: center, radius: outerRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // 12 subtle hour graduation ticks around outer bezel
    for i in 0..<12 {
        let angle = CGFloat(i) * (.pi / 6.0)
        let isCardinal = (i % 3 == 0)
        let innerTick = outerRadius - (isCardinal ? 26 : 14)
        let p1 = CGPoint(x: center.x + cos(angle) * innerTick, y: center.y + sin(angle) * innerTick)
        let p2 = CGPoint(x: center.x + cos(angle) * outerRadius, y: center.y + sin(angle) * outerRadius)
        ctx.setStrokeColor(subtleStroke)
        ctx.setLineWidth(isCardinal ? 6 : 3)
        ctx.setLineCap(.round)
        ctx.move(to: p1)
        ctx.addLine(to: p2)
        ctx.strokePath()
    }

    // Subtle full orbital track ring
    let mainRadius: CGFloat = 244
    ctx.setStrokeColor(faintTrack)
    ctx.setLineWidth(76)
    ctx.addArc(center: center, radius: mainRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Bold 255-degree monochrome focus flow arc (from 12 o'clock clockwise around to ~8:30)
    // Note: CGContext coordinates have +Y upward, so 12 o'clock is +pi/2, 3 o'clock is 0, 6 o'clock is -pi/2, 9 o'clock is -pi
    ctx.setStrokeColor(fgColor)
    ctx.setLineWidth(76)
    ctx.setLineCap(.round)
    ctx.addArc(center: center, radius: mainRadius, startAngle: .pi * 0.48, endAngle: -.pi * 0.90, clockwise: true)
    ctx.strokePath()

    // Minimalist rounded TimeBlock square positioned cleanly in the open top-left quadrant (10:30 position)
    let blockAngle: CGFloat = .pi * 0.76
    let blockCenter = CGPoint(
        x: center.x + cos(blockAngle) * mainRadius,
        y: center.y + sin(blockAngle) * mainRadius
    )
    let blockSize: CGFloat = 104
    let blockRect = CGRect(
        x: blockCenter.x - blockSize / 2,
        y: blockCenter.y - blockSize / 2,
        width: blockSize,
        height: blockSize
    )
    let roundedBlock = CGPath(roundedRect: blockRect, cornerWidth: 26, cornerHeight: 26, transform: nil)
    ctx.setFillColor(fgColor)
    ctx.addPath(roundedBlock)
    ctx.fillPath()

    // Center precision chronograph pivot dot + angled minimalist focus hand pointing to 2 o'clock
    let handAngle: CGFloat = .pi * 0.22
    ctx.setStrokeColor(fgColor)
    ctx.setLineWidth(32)
    ctx.setLineCap(.round)
    ctx.move(to: center)
    ctx.addLine(to: CGPoint(
        x: center.x + cos(handAngle) * 118,
        y: center.y + sin(handAngle) * 118
    ))
    ctx.strokePath()

    ctx.setFillColor(fgColor)
    ctx.fillEllipse(in: CGRect(x: center.x - 32, y: center.y - 32, width: 64, height: 64))
}

func writeRGBIcon(path: String, isDark: Bool) {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        fatalError("Failed to create RGB CGContext")
    }
    drawFlowMonochromeGlyph(in: ctx, isDark: isDark, isGrayscale: false)
    guard let img = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create RGB image destination for \(path)")
    }
    CGImageDestinationAddImage(dest, img, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to finalize \(path)")
    }
    print("Wrote \(path)")
}

func writeGrayscaleTintedIcon(path: String) {
    let graySpace = CGColorSpaceCreateDeviceGray()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size,
        space: graySpace,
        bitmapInfo: CGImageAlphaInfo.none.rawValue
    ) else {
        fatalError("Failed to create Gray CGContext")
    }
    drawFlowMonochromeGlyph(in: ctx, isDark: true, isGrayscale: true)
    guard let img = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create Gray image destination for \(path)")
    }
    CGImageDestinationAddImage(dest, img, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to finalize \(path)")
    }
    print("Wrote \(path)")
}

let dir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Flow/Assets.xcassets/AppIcon.appiconset"

writeRGBIcon(path: "\(dir)/AppIcon-Light.png", isDark: false)
writeRGBIcon(path: "\(dir)/AppIcon-Dark.png", isDark: true)
writeRGBIcon(path: "\(dir)/AppIcon-Tinted.png", isDark: true)
