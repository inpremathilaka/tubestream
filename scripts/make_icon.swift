import Cocoa
import CoreGraphics

func renderIconPNG(pixelSize: Int) -> Data {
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

    let scale = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    let rect = NSRect(x: 0, y: 0, width: 1024, height: 1024)
    let insetRect = rect.insetBy(dx: 84, dy: 84)
    let bgPath = NSBezierPath(roundedRect: insetRect, xRadius: 190, yRadius: 190)

    let bgGrad = NSGradient(
        starting: NSColor(srgbRed: 0.14, green: 0.08, blue: 0.12, alpha: 1.0),
        ending: NSColor(srgbRed: 0.05, green: 0.05, blue: 0.07, alpha: 1.0)
    )!
    bgGrad.draw(in: bgPath, angle: -90)

    NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.12).setStroke()
    bgPath.lineWidth = 6
    bgPath.stroke()

    let circleRect = NSRect(x: 242, y: 242, width: 540, height: 540)
    let circlePath = NSBezierPath(ovalIn: circleRect)
    let redGrad = NSGradient(
        starting: NSColor(srgbRed: 1.0, green: 0.16, blue: 0.24, alpha: 1.0),
        ending: NSColor(srgbRed: 0.78, green: 0.02, blue: 0.12, alpha: 1.0)
    )!
    redGrad.draw(in: circlePath, angle: -60)

    let ringRect = NSRect(x: 186, y: 186, width: 652, height: 652)
    let ringPath = NSBezierPath(ovalIn: ringRect)
    NSColor(srgbRed: 1.0, green: 0.25, blue: 0.35, alpha: 0.35).setStroke()
    ringPath.lineWidth = 14
    ringPath.stroke()

    let playPath = NSBezierPath()
    playPath.move(to: NSPoint(x: 446, y: 382))
    playPath.line(to: NSPoint(x: 446, y: 642))
    playPath.line(to: NSPoint(x: 668, y: 512))
    playPath.close()
    NSColor.white.setFill()
    playPath.fill()

    NSGraphicsContext.restoreGraphicsState()

    let cgImage = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])!
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

// Optional PNG export mode: swift src/make_icon.swift --png <size> <outPath>
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--png" {
    let size = max(16, Int(CommandLine.arguments[2]) ?? 256)
    let pngPath = CommandLine.arguments[3]
    let pngData = renderIconPNG(pixelSize: size)
    try! pngData.write(to: URL(fileURLWithPath: pngPath))
    exit(0)
}

// Build Apple .icns container directly using PNG icon types
let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
var pngCache: [Int: Data] = [:]
for (typeCode, px) in chunks {
    let png = pngCache[px] ?? {
        let d = renderIconPNG(pixelSize: px)
        pngCache[px] = d
        return d
    }()
    body.append(typeCode.data(using: .ascii)!)
    appendUInt32BE(&body, UInt32(8 + png.count))
    body.append(png)
}

var icns = Data()
icns.append("icns".data(using: .ascii)!)
appendUInt32BE(&icns, UInt32(8 + body.count))
icns.append(body)

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
try! icns.write(to: URL(fileURLWithPath: outPath))
