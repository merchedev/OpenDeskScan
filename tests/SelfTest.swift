import Foundation
import AppKit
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

        // 0b. Detección de varias áreas y de una sola página.
        let tickets = makeTicketsImage()
        let ticketAnalysis = try ScanSplitAnalysis(image: tickets).unwrap("No se pudo analizar la imagen de tickets")
        let ticketRegions = ticketAnalysis.proposedRegions()
        precondition(ticketRegions.count == 4, "Deben detectarse 4 tickets, no \(ticketRegions.count)")
        let singlePage = makeSinglePageImage()
        let singleAnalysis = try ScanSplitAnalysis(image: singlePage).unwrap("No se pudo analizar la página única")
        let singleRegions = singleAnalysis.proposedRegions()
        precondition(singleRegions.count == 1, "Una página con párrafos no debe dividirse, no \(singleRegions.count) áreas")
        print("OK detección de 4 áreas y de una página única")

        // 0c. Añadir varias páginas se deshace en un solo paso.
        let undoSession = try DocumentSession.create(profile: ScanProfile(name: "Autotest deshacer"))
        defer { try? undoSession.discardDraft() }
        let dummyPages = (0..<3).map { _ in
            ScanPage(paperSize: .free, ocrState: .none, dpi: 72)
        }
        undoSession.addScannedPages(dummyPages)
        precondition(undoSession.pageCount == 3, "Deben añadirse 3 páginas")
        undoSession.undo()
        precondition(undoSession.pageCount == 0, "Deshacer debe quitar las 3 páginas")
        print("OK deshacer por lotes")

        // 0d. Manifiestos antiguos sin grupos siguen abriéndose.
        let legacyPage = ScanPage(derivedPDF: "pages/legacy/derived.pdf", paperSize: .free, ocrState: .none, dpi: 72)
        let legacyDocument = ScanDocument(profile: ScanProfile(name: "Autotest legado"), pages: [legacyPage])
        let legacyData = try JSONEncoder().encode(legacyDocument)
        var legacyObject = try JSONSerialization.jsonObject(with: legacyData) as! [String: Any]
        legacyObject.removeValue(forKey: "groups")
        var legacyPages = legacyObject["pages"] as? [[String: Any]] ?? []
        if !legacyPages.isEmpty {
            legacyPages[0].removeValue(forKey: "groupID")
            legacyObject["pages"] = legacyPages
        }
        let cleanedData = try JSONSerialization.data(withJSONObject: legacyObject)
        let decoded = try JSONDecoder().decode(ScanDocument.self, from: cleanedData)
        precondition(decoded.groups == nil, "Un manifiesto antiguo no debe tener grupos")
        precondition(decoded.pages.first?.groupID == nil, "Una página antigua no debe tener grupo")
        print("OK compatibilidad con borradores antiguos")

        // 0e. Guardar un lote crea un archivo por grupo.
        let batchProfile = ScanProfile(name: "Autotest lote", format: .pdf)
        let firstGroup = ScanGroup(title: "Autotest lote 1")
        let secondGroup = ScanGroup(title: "Autotest lote 2")
        let batchID = UUID()
        var batchPages: [ScanPage] = []
        for (index, groupID) in [firstGroup.id, firstGroup.id, secondGroup.id].enumerated() {
            let pageID = UUID()
            let pageDirectory = AppPaths.draftDirectory(for: batchID)
                .appendingPathComponent("pages/\(pageID.uuidString)", isDirectory: true)
            try fm.createDirectory(at: pageDirectory, withIntermediateDirectories: true)
            let pdfURL = pageDirectory.appendingPathComponent("derived.pdf")
            try PDFService.makePDF(from: makeSolidImage(index: index), dpi: 72, to: pdfURL)
            batchPages.append(
                ScanPage(
                    id: pageID,
                    derivedPDF: "pages/\(pageID.uuidString)/derived.pdf",
                    paperSize: .free,
                    ocrState: .none,
                    dpi: 72,
                    groupID: groupID
                )
            )
        }
        let batchDocument = ScanDocument(
            id: batchID,
            profile: batchProfile,
            pages: batchPages,
            groups: [firstGroup, secondGroup]
        )
        let batchStore = DraftStore()
        let batchDirectory = try batchStore.createDraft(batchDocument)
        let batchSession = DocumentSession(
            document: batchDocument,
            directory: batchDirectory,
            draftStore: batchStore
        )
        let savedBatch = try await batchSession.saveAll()
        precondition(savedBatch.count == 2, "El lote debe guardar 2 archivos")
        precondition(PDFService.pageCount(of: savedBatch[0]) == 2, "El primer documento debe tener 2 páginas")
        precondition(PDFService.pageCount(of: savedBatch[1]) == 1, "El segundo documento debe tener 1 página")
        precondition(!fm.fileExists(atPath: batchDirectory.path), "El borrador del lote debe eliminarse")
        print("OK guardado de lote: \(savedBatch.map(\.lastPathComponent).joined(separator: ", "))")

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

private func makeSolidImage(index: Int) -> CGImage {
    let colors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.85, 0.20, 0.20),
        (0.20, 0.55, 0.85),
        (0.25, 0.70, 0.35)
    ]
    let color = colors[index % colors.count]
    let width = 240
    let height = 320
    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(NSColor(calibratedRed: color.0, green: color.1, blue: color.2, alpha: 1).cgColor)
    context.fill(CGRect(x: 30, y: 40, width: 180, height: 240))
    return context.makeImage()!
}

private func makeDetectionCanvas(width: Int = 1800, height: Int = 1200) -> CGContext {
    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(NSColor(calibratedWhite: 0.92, alpha: 1).cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context
}

private func drawDetectionPaper(_ context: CGContext, rect: CGRect, lines: Int) {
    context.setFillColor(NSColor.white.cgColor)
    context.fill(rect)
    context.setStrokeColor(NSColor(calibratedWhite: 0.75, alpha: 1).cgColor)
    context.setLineWidth(2)
    context.stroke(rect)
    context.setFillColor(NSColor.black.cgColor)
    let inset = rect.insetBy(dx: rect.width * 0.08, dy: rect.height * 0.10)
    let lineHeight = max(3, rect.height * 0.018)
    let gap = max(4, rect.height * 0.035)
    for index in 0..<lines {
        let y = inset.maxY - CGFloat(index) * (lineHeight + gap)
        guard y > inset.minY + lineHeight else { break }
        let width = inset.width * (index % 4 == 0 ? 0.65 : 0.9)
        context.fill(CGRect(x: inset.minX, y: y, width: width, height: lineHeight))
    }
}

private func makeTicketsImage() -> CGImage {
    let context = makeDetectionCanvas()
    drawDetectionPaper(context, rect: CGRect(x: 110, y: 90, width: 700, height: 480), lines: 12)
    drawDetectionPaper(context, rect: CGRect(x: 990, y: 90, width: 700, height: 480), lines: 10)
    drawDetectionPaper(context, rect: CGRect(x: 110, y: 640, width: 700, height: 480), lines: 9)
    drawDetectionPaper(context, rect: CGRect(x: 990, y: 640, width: 700, height: 480), lines: 14)
    return context.makeImage()!
}

private func makeSinglePageImage() -> CGImage {
    let context = makeDetectionCanvas()
    drawDetectionPaper(context, rect: CGRect(x: 260, y: 70, width: 1280, height: 1060), lines: 38)
    return context.makeImage()!
}

private func pixelColor(in image: CGImage, x: Int, y: Int) -> (Int, Int, Int) {
    guard let cfData = image.dataProvider?.data else { return (-1, -1, -1) }
    let data = cfData as Data
    let offset = y * image.bytesPerRow + x * 4
    guard offset + 2 < data.count else { return (-1, -1, -1) }
    return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
}
