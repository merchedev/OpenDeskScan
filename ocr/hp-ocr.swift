import Foundation
import AppKit
import Vision
import CoreGraphics
import ImageIO

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count >= 4 else {
    fail("Uso: hp-ocr <imagen> <pdf-salida> <dpi> [txt-salida]")
}

let inputURL = URL(fileURLWithPath: args[1])
let outputURL = URL(fileURLWithPath: args[2])
let dpi = Double(args[3]) ?? 300.0
let textArg = args.count >= 5 ? args[4] : "-"
let quality = args.count >= 6 ? (Int(args[5]) ?? 85) : 85
let textURL: URL? = (textArg == "-" || textArg.isEmpty) ? nil : URL(fileURLWithPath: textArg)

guard let nsImage = NSImage(contentsOf: inputURL),
      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fail("No se pudo abrir la imagen: \(inputURL.path)")
}

let width = cgImage.width
let height = cgImage.height
let pageWidth = CGFloat(width) * 72.0 / CGFloat(dpi)
let pageHeight = CGFloat(height) * 72.0 / CGFloat(dpi)

let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.usesLanguageCorrection = true
request.recognitionLanguages = ["es-ES", "en-US"]
if #available(macOS 13.0, *) {
    request.automaticallyDetectsLanguage = true
}

let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
do {
    try handler.perform([request])
} catch {
    fail("Error de OCR: \(error)")
}

let observations = request.results ?? []
var textLines: [String] = []
for observation in observations {
    if let candidate = observation.topCandidates(1).first {
        textLines.append(candidate.string)
    }
}
let text = textLines.joined(separator: "\n")
if let textURL = textURL {
    do {
        try text.write(to: textURL, atomically: true, encoding: .utf8)
    } catch {
        fail("No se pudo escribir el texto: \(error)")
    }
}

var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
guard let consumer = CGDataConsumer(url: outputURL as CFURL),
      let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
    fail("No se pudo crear el PDF")
}

// La imagen del PDF se comprime a JPEG si quality < 100. El OCR se hace
// siempre sobre la imagen original, así que el texto no pierde precisión.
var pdfImage = cgImage
if quality > 0 && quality < 100 {
    let jpegData = NSMutableData()
    if let destination = CGImageDestinationCreateWithData(jpegData as CFMutableData,
                                                          "public.jpeg" as CFString,
                                                          1,
                                                          nil) {
        let properties = [kCGImageDestinationLossyCompressionQuality: Double(quality) / 100.0] as CFDictionary
        CGImageDestinationAddImage(destination, cgImage, properties)
        if CGImageDestinationFinalize(destination),
           let source = CGImageSourceCreateWithData(jpegData as CFData, nil),
           let jpegImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            pdfImage = jpegImage
        }
    }
}

context.beginPDFPage(nil)
context.draw(pdfImage, in: mediaBox)
context.setTextDrawingMode(.invisible)

for observation in observations {
    guard let candidate = observation.topCandidates(1).first else { continue }
    let box = observation.boundingBox
    let rect = CGRect(
        x: box.minX * pageWidth,
        y: box.minY * pageHeight,
        width: box.width * pageWidth,
        height: box.height * pageHeight
    )
    let fontSize = max(rect.height * 0.8, 1)
    let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): NSColor.clear.cgColor
    ]
    let attributed = NSAttributedString(string: candidate.string, attributes: attributes)
    let line = CTLineCreateWithAttributedString(attributed)
    context.textPosition = CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.2)
    CTLineDraw(line, context)
}

context.endPDFPage()
context.closePDF()

print("OCR OK: \(textLines.count) líneas, JPEG \(quality)")
