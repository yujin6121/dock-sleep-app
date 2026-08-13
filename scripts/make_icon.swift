#!/usr/bin/env swift

import AppKit
import Foundation

// 사용법: swift make_icon.swift <iconset-dir>
// 달(moon.zzz.fill) 아이콘을 macOS 앱 아이콘 형식으로 렌더링해 iconset에 씁니다.

guard CommandLine.arguments.count >= 2 else {
    FileHandle.standardError.write(Data("usage: make_icon.swift <iconset-dir>\n".utf8))
    exit(1)
}

let iconsetDir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let specs: [(name: String, px: CGFloat)] = [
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

let topColor = NSColor(calibratedRed: 0.28, green: 0.56, blue: 0.95, alpha: 1)
let bottomColor = NSColor(calibratedRed: 0.08, green: 0.27, blue: 0.52, alpha: 1)

func renderIcon(px: CGFloat, url: URL) throws {
    let image = NSImage(size: NSSize(width: px, height: px))
    image.lockFocus()

    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    let corner = px * 0.22
    let background = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)
    NSGradient(starting: topColor, ending: bottomColor)?.draw(in: background, angle: -90)

    if let symbol = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: nil) {
        let config = NSImage.SymbolConfiguration(pointSize: px * 0.5, weight: .regular)
        let sized = symbol.withSymbolConfiguration(config) ?? symbol
        let side = px * 0.55
        let symbolRect = NSRect(
            x: (px - side) / 2,
            y: (px - side) / 2,
            width: side,
            height: side
        )
        sized.draw(in: symbolRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: false, hints: nil)
    }

    image.unlockFocus()

    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "make_icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG 렌더링 실패 (\(px)px)"])
    }
    try png.write(to: url)
}

for spec in specs {
    try renderIcon(px: spec.px, url: iconsetDir.appendingPathComponent(spec.name))
}

print("==> iconset generated at \(iconsetDir.path)")