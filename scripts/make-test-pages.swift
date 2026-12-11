import AppKit
import Foundation

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/test-pages", isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

let width = 2480
let height = 3508

func makePage(number: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    let margin: CGFloat = 260
    let content = NSRect(x: margin, y: margin, width: CGFloat(width) - margin * 2, height: CGFloat(height) - margin * 2)
    NSColor.black.setStroke()
    let border = NSBezierPath(rect: content)
    border.lineWidth = 3
    border.stroke()

    let title = "DOCUMENTO DE PRUEBA — PÁGINA \(number)"
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.boldSystemFont(ofSize: 54),
        .foregroundColor: NSColor.black
    ]
    title.draw(in: NSRect(x: content.minX + 70, y: content.maxY - 150, width: content.width - 140, height: 80), withAttributes: titleAttrs)

    let bodyAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 32),
        .foregroundColor: NSColor.black
    ]
    var y = content.maxY - 280
    for index in 1...18 {
        let text = "Línea \(index) de la página \(number). Este texto sirve para probar el OCR, el recorte y el orden de las páginas."
        text.draw(in: NSRect(x: content.minX + 70, y: y, width: content.width - 140, height: 48), withAttributes: bodyAttrs)
        y -= 72
    }

    let footerAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 28),
        .foregroundColor: NSColor.darkGray
    ]
    "Página \(number) de 2 · OpenDeskScan".draw(
        in: NSRect(x: content.minX + 70, y: content.minY + 50, width: content.width - 140, height: 40),
        withAttributes: footerAttrs
    )

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

for number in 1...2 {
    let rep = makePage(number: number)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("No se pudo generar la página \(number)")
    }
    let url = outputDirectory.appendingPathComponent("page\(number).png")
    try png.write(to: url)
    print(url.path)
}
