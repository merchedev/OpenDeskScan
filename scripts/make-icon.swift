import AppKit
import Foundation

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIcon-1024.png"
let size: CGFloat = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("No se pudo crear el lienzo del icono")
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let full = NSRect(x: 0, y: 0, width: size, height: size)
NSColor.clear.setFill()
full.fill()

let background = NSBezierPath(roundedRect: full.insetBy(dx: 42, dy: 42), xRadius: 210, yRadius: 210)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.05, green: 0.27, blue: 0.56, alpha: 1),
    NSColor(calibratedRed: 0.08, green: 0.58, blue: 0.62, alpha: 1)
])!
gradient.draw(in: background, angle: -55)

// Brillo superior
let highlight = NSBezierPath(roundedRect: full.insetBy(dx: 42, dy: 42), xRadius: 210, yRadius: 210)
NSColor.white.withAlphaComponent(0.09).setFill()
highlight.fill()

// Página
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowBlurRadius = 38
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.set()

let pageRect = NSRect(x: 270, y: 190, width: 484, height: 620)
let page = NSBezierPath(roundedRect: pageRect, xRadius: 28, yRadius: 28)
NSColor.white.setFill()
page.fill()
NSGraphicsContext.restoreGraphicsState()

// Líneas de texto
let lineColor = NSColor(calibratedWhite: 0.72, alpha: 1)
let lineWidths: [CGFloat] = [0.76, 0.62, 0.70, 0.54, 0.66, 0.43]
var y = pageRect.maxY - 118
for (index, ratio) in lineWidths.enumerated() {
    let height: CGFloat = index == 0 ? 16 : 12
    let width = (pageRect.width - 96) * ratio
    let lineRect = NSRect(x: pageRect.minX + 48, y: y, width: width, height: height)
    lineColor.setFill()
    NSBezierPath(roundedRect: lineRect, xRadius: height / 2, yRadius: height / 2).fill()
    y -= 32
}

// Línea de escaneo
let beamRect = NSRect(x: pageRect.minX + 34, y: pageRect.minY + 212, width: pageRect.width - 68, height: 8)
NSColor(calibratedRed: 0.08, green: 0.67, blue: 0.70, alpha: 1).setFill()
NSBezierPath(roundedRect: beamRect, xRadius: 4, yRadius: 4).fill()

// Barra del escáner
let scannerRect = NSRect(x: 196, y: 116, width: 632, height: 74)
let scanner = NSBezierPath(roundedRect: scannerRect, xRadius: 37, yRadius: 37)
NSColor(calibratedWhite: 0.10, alpha: 0.92).setFill()
scanner.fill()
let slotRect = NSRect(x: scannerRect.minX + 42, y: scannerRect.midY - 7, width: scannerRect.width - 84, height: 14)
NSColor(calibratedRed: 0.10, green: 0.72, blue: 0.74, alpha: 1).setFill()
NSBezierPath(roundedRect: slotRect, xRadius: 7, yRadius: 7).fill()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("No se pudo generar el PNG")
}
try png.write(to: URL(fileURLWithPath: outputPath))
print(outputPath)
