import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func srgbColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, a])!
}

func hexColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return srgbColor(r, g, b, alpha)
}

func squirclePath(center: CGPoint, halfSize: CGFloat, exponent: CGFloat = 5.0, steps: Int = 512) -> CGPath {
    let path = CGMutablePath()
    let power = 2.0 / exponent
    for i in 0..<steps {
        let theta = (2.0 * .pi * CGFloat(i)) / CGFloat(steps)
        let cosT = cos(theta)
        let sinT = sin(theta)
        let x = center.x + halfSize * (cosT >= 0 ? 1 : -1) * pow(abs(cosT), power)
        let y = center.y + halfSize * (sinT >= 0 ? 1 : -1) * pow(abs(sinT), power)
        if i == 0 {
            path.move(to: CGPoint(x: x, y: y))
        } else {
            path.addLine(to: CGPoint(x: x, y: y))
        }
    }
    path.closeSubpath()
    return path
}

func renderIcon(pixelSize: Int) -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let scale = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    let center = CGPoint(x: 512, y: 512)
    let tileHalf: CGFloat = 412
    let tilePath = squirclePath(center: center, halfSize: tileHalf)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -14 * scale),
        blur: 28 * scale,
        color: srgbColor(0, 0, 0, 0.28)
    )
    ctx.setFillColor(hexColor(0x101218))
    ctx.addPath(tilePath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -3 * scale),
        blur: 6 * scale,
        color: srgbColor(0, 0, 0, 0.16)
    )
    ctx.setFillColor(hexColor(0x101218))
    ctx.addPath(tilePath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    let bgGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [hexColor(0x242933), hexColor(0x171B22), hexColor(0x101218)] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: 512, y: 924),
        end: CGPoint(x: 512, y: 100),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    let topSheen = CGGradient(
        colorsSpace: colorSpace,
        colors: [srgbColor(1, 1, 1, 0.065), srgbColor(1, 1, 1, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        topSheen,
        startCenter: CGPoint(x: 512, y: 870),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 870),
        endRadius: 500,
        options: []
    )

    let tealBounce = CGGradient(
        colorsSpace: colorSpace,
        colors: [srgbColor(45 / 255, 212 / 255, 191 / 255, 0.08), srgbColor(45 / 255, 212 / 255, 191 / 255, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        tealBounce,
        startCenter: CGPoint(x: 665, y: 665),
        startRadius: 0,
        endCenter: CGPoint(x: 665, y: 665),
        endRadius: 320,
        options: []
    )

    let rimPath = squirclePath(center: center, halfSize: 410.5)
    let rimStroke = rimPath.copy(strokingWithWidth: 3.0, lineCap: .round, lineJoin: .round, miterLimit: 4)
    ctx.saveGState()
    ctx.addPath(rimStroke)
    ctx.clip()
    let rimGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [srgbColor(1, 1, 1, 0.20), srgbColor(1, 1, 1, 0.04)] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        rimGradient,
        start: CGPoint(x: 512, y: 924),
        end: CGPoint(x: 512, y: 100),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()

    let ringRadius: CGFloat = 212
    let strokeWidth: CGFloat = pixelSize <= 32 ? 90 : 78

    ctx.saveGState()
    ctx.setStrokeColor(srgbColor(1, 1, 1, 0.085))
    ctx.setLineWidth(strokeWidth)
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()

    let arcBase = CGMutablePath()
    arcBase.addArc(center: center, radius: ringRadius, startAngle: .pi / 2, endAngle: 0, clockwise: false)
    let arcShape = arcBase.copy(strokingWithWidth: strokeWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -8 * scale),
        blur: 18 * scale,
        color: srgbColor(0, 0, 0, 0.35)
    )
    ctx.setFillColor(hexColor(0xD7DFE9))
    ctx.addPath(arcShape)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(arcShape)
    ctx.clip()
    let arcGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [hexColor(0xFFFFFF), hexColor(0xD7DFE9)] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        arcGradient,
        start: CGPoint(x: 512, y: 512 + ringRadius + strokeWidth / 2),
        end: CGPoint(x: 512, y: 512 - ringRadius - strokeWidth / 2),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()

    let orbCenter = CGPoint(
        x: 512 + ringRadius * cos(.pi / 4),
        y: 512 + ringRadius * sin(.pi / 4)
    )
    let orbRadius = (strokeWidth * 0.5) * 1.12
    let orbRect = CGRect(
        x: orbCenter.x - orbRadius,
        y: orbCenter.y - orbRadius,
        width: orbRadius * 2,
        height: orbRadius * 2
    )
    let orbPath = CGPath(ellipseIn: orbRect, transform: nil)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -4 * scale),
        blur: 26 * scale,
        color: srgbColor(45 / 255, 212 / 255, 191 / 255, 0.38)
    )
    ctx.setFillColor(hexColor(0x1FD1B8))
    ctx.addPath(orbPath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(orbPath)
    ctx.clip()
    let orbGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [hexColor(0x72F4E0), hexColor(0x1FD1B8), hexColor(0x0F9F8E)] as CFArray,
        locations: [0.0, 0.48, 1.0]
    )!
    ctx.drawLinearGradient(
        orbGradient,
        start: CGPoint(x: orbCenter.x - orbRadius * 0.65, y: orbCenter.y + orbRadius * 0.65),
        end: CGPoint(x: orbCenter.x + orbRadius * 0.65, y: orbCenter.y - orbRadius * 0.65),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()

    ctx.restoreGState()

    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    )!
    CGImageDestinationAddImage(destination, image, nil)
    if !CGImageDestinationFinalize(destination) {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to write \(url.path)"])
    }
}

func writePreview(to url: URL) throws {
    let width = 1200
    let height = 720
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setFillColor(hexColor(0xF5F5F7))
    ctx.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))

    ctx.setFillColor(hexColor(0x1E1E1E))
    ctx.fill(CGRect(x: width / 2, y: 0, width: width / 2, height: height))

    let sizes = [256, 128, 64, 32, 16]
    let topPositions: [CGFloat] = [660, 380, 224, 136, 80]

    for (index, size) in sizes.enumerated() {
        let icon = renderIcon(pixelSize: size)
        let s = CGFloat(size)
        let y = topPositions[index] - s
        let leftX = (CGFloat(width / 2) - s) / 2
        let rightX = CGFloat(width / 2) + (CGFloat(width / 2) - s) / 2
        ctx.draw(icon, in: CGRect(x: leftX, y: y, width: s, height: s))
        ctx.draw(icon, in: CGRect(x: rightX, y: y, width: s, height: s))
    }

    try writePNG(ctx.makeImage()!, to: url)
}

let iconSpecs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

var previewPath: String?
var i = 1
while i < CommandLine.arguments.count {
    if CommandLine.arguments[i] == "--preview", i + 1 < CommandLine.arguments.count {
        previewPath = CommandLine.arguments[i + 1]
        i += 2
    } else {
        i += 1
    }
}

let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let tempDir = URL(fileURLWithPath: "/tmp").appendingPathComponent("rvmp-icon-\(UUID().uuidString)")
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

var renderedCache: [Int: CGImage] = [:]
for (filename, size) in iconSpecs {
    let image = renderedCache[size] ?? renderIcon(pixelSize: size)
    renderedCache[size] = image
    try writePNG(image, to: iconsetDir.appendingPathComponent(filename))
}

let icnsURL = cwd.appendingPathComponent("Resources/AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
if process.terminationStatus != 0 {
    exit(process.terminationStatus)
}

if let previewPath {
    let previewURL = URL(fileURLWithPath: previewPath)
    try FileManager.default.createDirectory(at: previewURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try writePreview(to: previewURL)
}
