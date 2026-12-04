import AppKit

let files = FileManager.default
let script = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let root = script.deletingLastPathComponent().deletingLastPathComponent()
let resources = root.appendingPathComponent("Resources", isDirectory: true)
let temp = files.temporaryDirectory.appendingPathComponent("HaftalikPlan-\(UUID())")
let iconset = temp.appendingPathComponent("AppIcon.iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
try files.createDirectory(at: resources, withIntermediateDirectories: true)
defer { try? files.removeItem(at: temp) }

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGContext(data: nil, width: 1024, height: 1024,
                       bitsPerComponent: 8, bytesPerRow: 0, space: space,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, radius: CGFloat, fill: CGColor) {
    canvas.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    canvas.setFillColor(fill)
    canvas.fillPath()
}

let base = CGRect(x: 98, y: 98, width: 828, height: 828)
let silhouette = CGPath(roundedRect: base, cornerWidth: 188, cornerHeight: 188, transform: nil)
canvas.saveGState()
canvas.setShadow(offset: CGSize(width: 0, height: -16), blur: 35, color: color(0x20173D, 0.40))
rounded(base, radius: 188, fill: color(0x5746A9))
canvas.restoreGState()
canvas.saveGState()
canvas.addPath(silhouette)
canvas.clip()
let gradient = CGGradient(colorsSpace: space, colors: [
    color(0xB3A6F3), color(0x7770CE), color(0x45378E)
] as CFArray, locations: [0, 0.45, 1])!
canvas.drawLinearGradient(gradient, start: CGPoint(x: 155, y: 900),
                          end: CGPoint(x: 835, y: 105), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
canvas.restoreGState()

canvas.saveGState()
canvas.setShadow(offset: CGSize(width: 0, height: -13), blur: 27, color: color(0x30226E, 0.38))
rounded(CGRect(x: 241, y: 224, width: 542, height: 576), radius: 65, fill: color(0xF9F7FF))
canvas.restoreGState()
rounded(CGRect(x: 300, y: 719, width: 154, height: 23), radius: 11, fill: color(0x5A4EAC))
rounded(CGRect(x: 676, y: 716, width: 43, height: 29), radius: 13, fill: color(0xDDD6FA))

let marks: [Int: UInt32] = [0: 0x6A51BC, 2: 0x2C8B83, 4: 0x4779C4, 6: 0x6A51BC,
                            8: 0x2C8B83, 10: 0x4779C4, 12: 0x6A51BC, 16: 0x4779C4]
for row in 0..<7 {
    let y = 649 - CGFloat(row) * 58
    rounded(CGRect(x: 300, y: y + 14, width: 34, height: 9), radius: 4, fill: color(0xB8AECF))
    for column in 0..<3 {
        let x = 364 + CGFloat(column) * 122
        let tile = CGRect(x: x, y: y, width: 110, height: 41)
        let mark = marks[row * 3 + column]
        rounded(tile, radius: 12, fill: mark.map { color($0, 0.20) } ?? color(0xEEEAF7))
        if let mark {
            canvas.setStrokeColor(color(mark))
            canvas.setLineWidth(6)
            canvas.setLineCap(.round)
            canvas.setLineJoin(.round)
            canvas.move(to: CGPoint(x: x + 42, y: y + 21))
            canvas.addLine(to: CGPoint(x: x + 50, y: y + 13))
            canvas.addLine(to: CGPoint(x: x + 66, y: y + 29))
            canvas.strokePath()
        }
    }
}

let artwork = canvas.makeImage()!
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let scaled = CGContext(data: nil, width: pixels, height: pixels,
                               bitsPerComponent: 8, bytesPerRow: 0, space: space,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        scaled.interpolationQuality = .high
        scaled.draw(artwork, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let image = NSBitmapImageRep(cgImage: scaled.makeImage()!)
        let suffix = scale == 1 ? "" : "@2x"
        try image.representation(using: .png, properties: [:])!
            .write(to: iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { exit(iconutil.terminationStatus) }
