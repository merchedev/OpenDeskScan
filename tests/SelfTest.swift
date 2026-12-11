import Foundation
import PDFKit

@main
struct SelfTest {
    @MainActor
    static func main() async throws {
        let fm = FileManager.default
        guard let rootPath = ProcessInfo.processInfo.environment["ESCANEAR_TEST_ROOT"] else {
            fatalError("Falta ESCANEAR_TEST_ROOT")
        }
        let root = URL(fileURLWithPath: rootPath, isDirectory: true)
        try? fm.removeItem(at: root.appendingPathComponent("Application Support/OpenDeskScan"))
        try? fm.removeItem(at: root.appendingPathComponent("Pictures/OpenDeskScan"))
        try? fm.removeItem(at: root.appendingPathComponent("counter"))
        try AppPaths.ensureDirectories()

        // 0. El recorte usa coordenadas de arriba-izquierda, sin invertir la Y.
        let testImage = makeQuadrantImage()
        let topLeft = try PDFService.crop(
            testImage,
            normalizedRect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        ).unwrap("No se pudo recortar la imagen de prueba")
        let color = pixelColor(in: topLeft, x: 1, y: 1)
        precondition(color == (255, 0, 0), "El recorte superior izquierdo debe ser rojo, no \(color)")
        let rotated = try PDFService.rotate(testImage, degrees: 90).unwrap("No se pudo rotar la imagen de prueba")
        let rotatedColor = pixelColor(in: rotated, x: 3, y: 0)
        precondition(rotatedColor == (255, 0, 0), "90° a la derecha debe llevar el rojo arriba a la derecha, no \(rotatedColor)")
        print("OK coordenadas de recorte y rotación")

        // 1. PDF + OCR + TXT, dos páginas, reordenadas.
        let profile = ScanProfile(name: "Autotest TXT", format: .pdfOCRTXT)
        let session = try DocumentSession.create(profile: profile)
        try await session.addScannedPage(paper: .a4)
        try await session.addScannedPage(paper: .a4)
        precondition(session.pageCount == 2, "Deben existir dos páginas")
        precondition(session.pages.allSatisfy { $0.sourceImage != nil }, "Cada página debe conservar el escaneo completo")
        precondition(session.pages.allSatisfy { $0.ocrState == .pending }, "El OCR debe quedar pendiente hasta guardar")
        precondition(session.pages.allSatisfy { $0.text == nil }, "Escanear no debe ejecutar OCR")

        let second = session.pages[1]
        session.movePage(second.id, to: 0)
        precondition(session.pages[0].id == second.id, "La página 2 debe quedar primera")

        let savedPDF = try await session.save()
        let savedTXT = savedPDF.deletingPathExtension().appendingPathExtension("txt")
        precondition(fm.fileExists(atPath: savedPDF.path), "No se guardó el PDF")
        precondition(fm.fileExists(atPath: savedTXT.path), "No se guardó el TXT")
        let text = try String(contentsOf: savedTXT, encoding: .utf8)
        precondition(text.contains("Página 1"), "El TXT no tiene Página 1")
        precondition(text.contains("Página 2"), "El TXT no tiene Página 2")
        precondition(PDFService.pageCount(of: savedPDF) == 2, "El PDF debe tener 2 páginas")
        print("OK TXT: \(savedPDF.lastPathComponent) + \(savedTXT.lastPathComponent)")

        // 2. Recorte desde el escaneo completo y recuperación del área.
        let cropSession = try DocumentSession.create(profile: ScanProfile(name: "Autotest recorte", format: .pdfOCRTXT))
        try await cropSession.addScannedPage(paper: .full)
        let originalPage = try cropSession.pages.first.unwrap("Falta la página para recortar")
        let pageID = originalPage.id
        let sourceURL = try cropSession.sourceURL(originalPage).unwrap("Falta el escaneo completo")
        let sourceImage = try PDFService.loadImage(at: sourceURL).unwrap("No se pudo leer el escaneo completo")

        try await cropSession.applyCrop(pageID: pageID, normalizedRect: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8))
        precondition(cropSession.pages.first?.isEdited == true, "El recorte debe marcar la página como editada")
        let croppedSize = try PDFService.pageSize(of: cropSession.pageURL(cropSession.pages[0]).unwrap("Falta el PDF recortado"))
            .unwrap("No se pudo leer el tamaño recortado")

        try await cropSession.changePaperSize(pageID: pageID, paper: .full)
        let fullSize = try PDFService.pageSize(of: cropSession.pageURL(cropSession.pages[0]).unwrap("Falta el PDF completo"))
            .unwrap("No se pudo leer el tamaño completo")
        let expectedWidth = CGFloat(sourceImage.width) * 72.0 / CGFloat(originalPage.dpi)
        precondition(croppedSize.width < fullSize.width, "El recorte debe ser menor que la página completa")
        precondition(abs(fullSize.width - expectedWidth) < 1.0, "Página completa debe recuperar todo el ancho escaneado")

        let croppedPDF = try await cropSession.save()
        print("OK recorte y recuperación: \(croppedPDF.lastPathComponent)")

        // 3. PNG de una sola página.
        let pngSession = try DocumentSession.create(profile: ScanProfile(name: "Autotest PNG", format: .png))
        try await pngSession.addScannedPage(paper: .full)
        let savedPNG = try await pngSession.save()
        precondition(savedPNG.pathExtension == "png", "Debe guardarse un PNG")
        precondition(fm.fileExists(atPath: savedPNG.path), "No se guardó el PNG")
        print("OK PNG: \(savedPNG.lastPathComponent)")

        print("SELF TEST OK")
    }
}

private extension Optional {
    func unwrap(_ message: String) throws -> Wrapped {
        guard let value = self else {
            throw AppError.message(message)
        }
        return value
    }
}

private func makeQuadrantImage() -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    // 4 × 4: cuadrante superior izquierdo rojo, superior derecho verde,
    // inferior izquierdo azul e inferior derecho amarillo.
    var bytes: [UInt8] = []
    for y in 0..<4 {
        for x in 0..<4 {
            let top = y < 2
            let left = x < 2
            let color: (UInt8, UInt8, UInt8)
            switch (top, left) {
            case (true, true): color = (255, 0, 0)
            case (true, false): color = (0, 255, 0)
            case (false, true): color = (0, 0, 255)
            case (false, false): color = (255, 255, 0)
            }
            bytes.append(contentsOf: [color.0, color.1, color.2, 255])
        }
    }
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(
        width: 4,
        height: 4,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: 16,
        space: colorSpace,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
    )!
}

private func pixelColor(in image: CGImage, x: Int, y: Int) -> (Int, Int, Int) {
    guard let cfData = image.dataProvider?.data else { return (-1, -1, -1) }
    let data = cfData as Data
    let offset = y * image.bytesPerRow + x * 4
    guard offset + 2 < data.count else { return (-1, -1, -1) }
    return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
}
