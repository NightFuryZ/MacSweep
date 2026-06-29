#!/usr/bin/swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    fatalError("usage: generate-icon.swift OUTPUT.icns")
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = FileManager.default.temporaryDirectory.appending(
    path: "MacSweep-\(UUID().uuidString).iconset"
)

try FileManager.default.createDirectory(
    at: iconset,
    withIntermediateDirectories: true
)
defer { try? FileManager.default.removeItem(at: iconset) }

func render(size: Int) -> CGImage {
    let space = CGColorSpaceCreateDeviceRGB()
    let bytesPerRow = size * 4
    let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: 1, y: -1)

    let scale = CGFloat(size) / 1024.0

    context.setFillColor(red: 0.04, green: 0.37, blue: 0.27, alpha: 1)
    let background = CGPath(roundedRect: CGRect(x: 0, y: 0, width: size, height: size), cornerWidth: 210 * scale, cornerHeight: 210 * scale, transform: nil)
    context.addPath(background)
    context.fillPath()

    context.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.setLineWidth(92 * scale)
    context.setLineCap(.round)

    let arc = CGMutablePath()
    arc.move(to: CGPoint(x: 230 * scale, y: 380 * scale))
    arc.addCurve(
        to: CGPoint(x: 790 * scale, y: 610 * scale),
        control1: CGPoint(x: 410 * scale, y: 250 * scale),
        control2: CGPoint(x: 650 * scale, y: 300 * scale)
    )
    context.addPath(arc)
    context.strokePath()

    context.setFillColor(red: 0.56, green: 0.92, blue: 0.76, alpha: 1)
    for point in [
        CGPoint(x: 690, y: 700),
        CGPoint(x: 790, y: 760),
        CGPoint(x: 840, y: 650)
    ] {
        let rect = CGRect(
            x: point.x * scale,
            y: point.y * scale,
            width: 58 * scale,
            height: 58 * scale
        )
        context.fillEllipse(in: rect)
    }

    return context.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        fatalError("cannot create png destination")
    }

    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        fatalError("cannot write png")
    }
}

for (pixels, name) in [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
] {
    try writePNG(render(size: pixels), to: iconset.appending(path: name))
}

try FileManager.default.createDirectory(
    at: output.deletingLastPathComponent(),
    withIntermediateDirectories: true
)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fatalError("iconutil failed")
}
