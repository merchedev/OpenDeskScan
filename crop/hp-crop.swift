import Foundation
import AppKit
import CoreImage
import Vision

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count >= 5 else {
    fail("Uso: hp-crop <imagen-entrada> <imagen-salida> <a4|a5|content|detect> <dpi> [auto|left|right] [--rect-only]")
}

let inputURL = URL(fileURLWithPath: args[1])
let outputURL = URL(fileURLWithPath: args[2])
let mode = args[3].lowercased()
let dpi = Double(args[4]) ?? 300.0
let anchor = args.count >= 6 && !args[5].hasPrefix("--") ? args[5].lowercased() : "auto"
let rectOnly = args.contains("--rect-only")

guard let nsImage = NSImage(contentsOf: inputURL),
      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fail("No se pudo abrir la imagen: \(inputURL.path)")
}

let imageWidth = CGFloat(cgImage.width)
let imageHeight = CGFloat(cgImage.height)
let imageRect = CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight)

// MARK: - Detección de contenido

/// Caja de contenido en coordenadas de imagen con origen arriba-izquierda.
/// Compara con el color de fondo del escáner para no depender solo de la tinta.
func contentBox() -> CGRect? {
    // Analiza una copia reducida para que 600/1200 ppp no disparen el tiempo.
    let analysis = scaledImage(cgImage, maxDimension: 1800)
    let rep = NSBitmapImageRep(cgImage: analysis)
    let width = rep.pixelsWide
    let height = rep.pixelsHigh
    let rowBytes = rep.bytesPerRow
    let samples = rep.samplesPerPixel
    guard samples >= 1, let bitmap = rep.bitmapData, width > 20, height > 20 else { return nil }

    func rgb(at pointer: UnsafeMutablePointer<UInt8>) -> (Int, Int, Int) {
        if samples >= 3 {
            return (Int(pointer[0]), Int(pointer[1]), Int(pointer[2]))
        }
        let gray = Int(pointer[0])
        return (gray, gray, gray)
    }

    let edge = max(4, min(width, height) / 100)

    // Color medio del borde: suele ser el fondo blanco del escáner.
    var bgR = 0
    var bgG = 0
    var bgB = 0
    var bgCount = 0
    let band = max(2, min(width, height) / 80)
    let bgStep = max(1, width / 400)
    func sampleBackgroundPixel(x: Int, y: Int) {
        let p = bitmap + y * rowBytes + x * samples
        let color = rgb(at: p)
        bgR += color.0; bgG += color.1; bgB += color.2
        bgCount += 1
    }
    for y in stride(from: edge, to: min(height - edge, edge + band), by: bgStep) {
        for x in stride(from: edge, to: width - edge, by: bgStep) {
            sampleBackgroundPixel(x: x, y: y)
        }
    }
    for y in stride(from: max(edge, height - edge - band), to: height - edge, by: bgStep) {
        for x in stride(from: edge, to: width - edge, by: bgStep) {
            sampleBackgroundPixel(x: x, y: y)
        }
    }
    for x in stride(from: edge, to: min(width - edge, edge + band), by: bgStep) {
        for y in stride(from: edge, to: height - edge, by: bgStep) {
            sampleBackgroundPixel(x: x, y: y)
        }
    }
    for x in stride(from: max(edge, width - edge - band), to: width - edge, by: bgStep) {
        for y in stride(from: edge, to: height - edge, by: bgStep) {
            sampleBackgroundPixel(x: x, y: y)
        }
    }
    let background = bgCount > 0
        ? (bgR / bgCount, bgG / bgCount, bgB / bgCount)
        : (255, 255, 255)

    var colCount = [Int](repeating: 0, count: width)
    var rowCount = [Int](repeating: 0, count: height)

    for y in edge..<(height - edge) {
        let row = bitmap + y * rowBytes
        for x in edge..<(width - edge) {
            let p = row + x * samples
            let color = rgb(at: p)
            let r = color.0, g = color.1, b = color.2
            let brightness = (r + g + b) / 3
            let difference = max(
                abs(r - background.0),
                abs(g - background.1),
                abs(b - background.2)
            )
            if brightness < 200 || difference > 8 {
                colCount[x] += 1
                rowCount[y] += 1
            }
        }
    }

    let minCountX = max(3, width / 400)
    let minCountY = max(3, height / 400)
    let xs = colCount.enumerated().filter { $0.element >= minCountX }.map { $0.offset }
    let ys = rowCount.enumerated().filter { $0.element >= minCountY }.map { $0.offset }
    guard let minX = xs.first, let maxX = xs.last,
          let minY = ys.first, let maxY = ys.last else {
        return nil
    }
    let scaleX = imageWidth / CGFloat(width)
    let scaleY = imageHeight / CGFloat(height)
    return CGRect(
        x: CGFloat(minX) * scaleX,
        y: CGFloat(minY) * scaleY,
        width: CGFloat(maxX - minX + 1) * scaleX,
        height: CGFloat(maxY - minY + 1) * scaleY
    )
}

func scaledImage(_ image: CGImage, maxDimension: CGFloat) -> CGImage {
    let width = CGFloat(image.width)
    let height = CGFloat(image.height)
    let scale = min(1, maxDimension / max(width, height))
    guard scale < 1 else { return image }
    let newWidth = max(1, Int(round(width * scale)))
    let newHeight = max(1, Int(round(height * scale)))
    guard let context = CGContext(
        data: nil,
        width: newWidth,
        height: newHeight,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return image }
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
    return context.makeImage() ?? image
}

/// Detecta el borde del papel o del documento con Vision.
/// Devuelve la caja en píxeles con origen arriba-izquierda.
func visionBox(content: CGRect?) -> CGRect? {
    let small = scaledImage(cgImage, maxDimension: 1800)
    let request = VNDetectRectanglesRequest()
    request.maximumObservations = 8
    request.minimumConfidence = 0.30
    request.minimumSize = 0.08
    request.minimumAspectRatio = 0.10
    request.maximumAspectRatio = 10.0
    request.quadratureTolerance = 45.0

    let handler = VNImageRequestHandler(cgImage: small, options: [:])
    do {
        try handler.perform([request])
    } catch {
        return nil
    }

    let smallWidth = CGFloat(small.width)
    let smallHeight = CGFloat(small.height)
    let scaledContent = content.map {
        CGRect(
            x: $0.minX * smallWidth / imageWidth,
            y: $0.minY * smallHeight / imageHeight,
            width: $0.width * smallWidth / imageWidth,
            height: $0.height * smallHeight / imageHeight
        )
    }

    var best: (rect: CGRect, area: CGFloat)?
    for observation in request.results ?? [] {
        let box = observation.boundingBox
        let rect = CGRect(
            x: box.minX * smallWidth,
            y: (1.0 - box.maxY) * smallHeight,
            width: box.width * smallWidth,
            height: box.height * smallHeight
        )
        let normalizedArea = (rect.width * rect.height) / (smallWidth * smallHeight)
        let aspect = rect.width / max(rect.height, 1)
        guard normalizedArea > 0.03, normalizedArea < 0.97,
              aspect > 0.10, aspect < 10.0 else { continue }

        if let scaledContent = scaledContent {
            let intersection = rect.intersection(scaledContent)
            let covered = intersection.isNull
                ? 0
                : (intersection.width * intersection.height) / max(scaledContent.width * scaledContent.height, 1)
            guard covered >= 0.75 else { continue }
        }

        if best == nil || normalizedArea > best!.area {
            best = (rect, normalizedArea)
        }
    }

    guard let best = best else { return nil }
    let scaleX = imageWidth / smallWidth
    let scaleY = imageHeight / smallHeight
    return CGRect(
        x: best.rect.minX * scaleX,
        y: best.rect.minY * scaleY,
        width: best.rect.width * scaleX,
        height: best.rect.height * scaleY
    )
}

func detectedContentBox() -> CGRect? {
    let content = contentBox()
    if let box = visionBox(content: content) {
        return box
    }
    return content
}

// MARK: - Recorte

func ciRect(fromTopLeft rect: CGRect) -> CGRect {
    CGRect(x: rect.minX,
           y: imageHeight - rect.maxY,
           width: rect.width,
           height: rect.height)
}

let PDFFullCrop = CGRect(x: 0, y: 0, width: 1, height: 1)

func normalizedRect(_ rect: CGRect) -> CGRect {
    let clipped = rect.intersection(imageRect)
    guard clipped.width > 0, clipped.height > 0 else { return PDFFullCrop }
    return CGRect(
        x: clipped.minX / imageWidth,
        y: clipped.minY / imageHeight,
        width: clipped.width / imageWidth,
        height: clipped.height / imageHeight
    )
}

func printRect(_ rect: CGRect) {
    let normalized = normalizedRect(rect)
    print(String(
        format: "RECT %.6f %.6f %.6f %.6f",
        normalized.minX,
        normalized.minY,
        normalized.width,
        normalized.height
    ))
}

func finish(_ rect: CGRect, label: String) -> Never {
    let clipped = rect.intersection(imageRect)
    guard clipped.width >= 2, clipped.height >= 2 else { noCrop() }
    printRect(clipped)
    if rectOnly {
        exit(0)
    }

    let ci = CIImage(cgImage: cgImage)
    let crop = ci.cropped(to: ciRect(fromTopLeft: clipped))
    let context = CIContext()
    guard let cropped = context.createCGImage(crop, from: crop.extent) else {
        fail("No se pudo generar la imagen recortada")
    }
    let rep = NSBitmapImageRep(cgImage: cropped)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fail("No se pudo convertir a PNG")
    }
    do {
        try data.write(to: outputURL)
    } catch {
        fail("No se pudo escribir: \(error)")
    }
    print("CROP \(cropped.width)x\(cropped.height) \(label)")
    exit(0)
}

func noCrop() -> Never {
    print("NO_CROP")
    exit(2)
}

func validContentCrop(_ rect: CGRect) -> Bool {
    let clipped = rect.intersection(imageRect)
    guard clipped.width > 0, clipped.height > 0 else { return false }
    let areaRatio = clipped.width * clipped.height / (imageWidth * imageHeight)
    let aspect = clipped.width / max(clipped.height, 1)
    return areaRatio >= 0.03 && areaRatio <= 0.97 && aspect >= 0.12 && aspect <= 8.0
}

let safeMargin: CGFloat = 4
let initialContentBox: CGRect? = (mode == "a4" || mode == "a5") ? contentBox() : nil

if mode == "a4" || mode == "a5" {
    let mmW: CGFloat = mode == "a4" ? 210.0 : 148.0
    let mmH: CGFloat = mode == "a4" ? 297.0 : 210.0
    let targetW = min(imageWidth, round(mmW / 25.4 * CGFloat(dpi)))
    let targetH = min(imageHeight, round(mmH / 25.4 * CGFloat(dpi)))
    guard targetW > 100, targetH > 100 else { noCrop() }

    let left = CGRect(x: 0, y: 0, width: targetW, height: targetH)
    let right = CGRect(x: imageWidth - targetW, y: 0, width: targetW, height: targetH)

    if anchor == "left" {
        finish(left, label: "\(mode)-left")
    }
    if anchor == "right" {
        finish(right, label: "\(mode)-right")
    }

    // Elige el lado que deja más margen blanco: elimina la franja sobrante.
    var chosenName = "left"
    var chosenRect = left
    if let initialContentBox = initialContentBox {
        let leftMargin = initialContentBox.minX
        let rightMargin = imageWidth - initialContentBox.maxX
        if rightMargin < leftMargin {
            chosenName = "right"
            chosenRect = right
        }
    }

    // En A4 el recorte es siempre fijo: evita el fallo de "no recorta".
    // En A5 se comprueba que el contenido quepa; si no, se prueba el otro lado.
    if mode == "a5", let initialContentBox = initialContentBox {
        if !chosenRect.insetBy(dx: safeMargin, dy: safeMargin).contains(initialContentBox) {
            if chosenName == "left",
               right.insetBy(dx: safeMargin, dy: safeMargin).contains(initialContentBox) {
                chosenName = "right"
                chosenRect = right
            } else if chosenName == "right",
                      left.insetBy(dx: safeMargin, dy: safeMargin).contains(initialContentBox) {
                chosenName = "left"
                chosenRect = left
            } else {
                noCrop()
            }
        }
    }

    finish(chosenRect, label: "\(mode)-\(chosenName)")
}

if mode == "content" || mode == "detect" {
    guard var box = detectedContentBox() else { noCrop() }
    let margin = round(3.0 / 25.4 * CGFloat(dpi))
    box = box.insetBy(dx: -margin, dy: -margin)
    box = box.intersection(imageRect.insetBy(dx: 1, dy: 1))
    guard validContentCrop(box) else { noCrop() }
    finish(box, label: "content")
}

fail("Modo desconocido: \(mode)")
