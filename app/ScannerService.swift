import Foundation
import AppKit

@MainActor
final class ScannerService {
    private let tools: ToolPaths
    private let draftStore: DraftStore
    private let settings: ScannerSettings

    init(
        tools: ToolPaths = AppPaths.tools,
        draftStore: DraftStore = DraftStore(),
        settings: ScannerSettings = .shared
    ) {
        self.tools = tools
        self.draftStore = draftStore
        self.settings = settings
    }

    // MARK: - Escanear

    func scanPage(
        documentID: UUID,
        pageID: UUID = UUID(),
        profile: ScanProfile,
        paper: PaperSize,
        progress: ((String) -> Void)? = nil
    ) async throws -> ScanPage {
        let pageDirectory = draftStore.pageDirectory(documentID: documentID, pageID: pageID)
        try FileManager.default.createDirectory(at: pageDirectory, withIntermediateDirectories: true)

        let sourceURL = pageDirectory.appendingPathComponent("source.png")
        try? FileManager.default.removeItem(at: sourceURL)

        progress?(L10n.t("Escaneando a %lld ppp…", profile.dpi))
        let scanResult = try await run(
            tools.scan,
            arguments: try scanArguments(mode: profile.color.rawValue, dpi: profile.dpi, output: sourceURL)
        )
        guard scanResult.status == 0, FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw AppError.tool("hp-scan", scanResult.status, scanResult.output)
        }

        guard let sourceImage = PDFService.loadImage(at: sourceURL) else {
            throw AppError.message(L10n.t("No se pudo leer la imagen escaneada."))
        }

        progress?(L10n.t("Preparando la página…"))
        let crop = await paperCrop(
            paper: paper,
            sourceURL: sourceURL,
            dpi: profile.dpi,
            rotation: 0,
            pageDirectory: pageDirectory
        )
        let image = croppedImage(sourceImage, normalizedRect: crop)
        let sourceRelative = draftStore.relativePath(from: sourceURL, documentID: documentID)

        if profile.format == .png {
            return try makePNGPage(
                documentID: documentID,
                pageID: pageID,
                pageDirectory: pageDirectory,
                image: image,
                sourceRelative: sourceRelative,
                crop: crop,
                paper: paper,
                dpi: profile.dpi
            )
        }

        return try makePDFPage(
            documentID: documentID,
            pageID: pageID,
            pageDirectory: pageDirectory,
            image: image,
            sourceRelative: sourceRelative,
            crop: crop,
            profile: profile,
            paper: paper
        )
    }

    /// Escanea todo el cristal sin recortar. Se usa para revisar varias áreas
    /// en una sola pasada.
    func scanFullPlaten(
        to sourceURL: URL,
        profile: ScanProfile,
        progress: ((String) -> Void)? = nil
    ) async throws {
        let directory = sourceURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: sourceURL)

        progress?(L10n.t("Escaneando toda la superficie a %lld ppp…", profile.dpi))
        let scanResult = try await run(
            tools.scan,
            arguments: try scanArguments(mode: profile.color.rawValue, dpi: profile.dpi, output: sourceURL)
        )
        guard scanResult.status == 0, FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw AppError.tool("hp-scan", scanResult.status, scanResult.output)
        }
        guard PDFService.imagePixelSize(at: sourceURL) != nil else {
            throw AppError.message(L10n.t("No se pudo leer la imagen escaneada."))
        }
    }

    /// Convierte un área del escaneo completo en una página normal: conserva
    /// el PNG completo para poder ampliar el recorte o restablecerlo después.
    func makeSplitPage(
        documentID: UUID,
        profile: ScanProfile,
        sourceRelative: String,
        region: CGRect,
        rotation: Int,
        progress: ((String) -> Void)? = nil
    ) throws -> ScanPage {
        let crop = clampedCrop(region)
        guard crop.width >= 0.01, crop.height >= 0.01 else {
            throw AppError.message(L10n.t("El área seleccionada es demasiado pequeña."))
        }

        let angle = normalizedDegrees(rotation)
        let rotated = rotatedCrop(crop, by: angle) ?? crop
        let stored = storedCropRect(rotated)
        let pageID = UUID()
        let page = ScanPage(
            id: pageID,
            sourceImage: sourceRelative,
            rotationDegrees: angle,
            cropNormalized: stored,
            initialCropNormalized: stored,
            initialRotationDegrees: angle,
            initialPaperSize: .free,
            paperSize: .free,
            isEdited: false,
            ocrState: profile.format.usesOCR ? .pending : .none,
            dpi: profile.dpi
        )

        progress?(L10n.t("Preparando el área…"))
        let pageDirectory = draftStore.pageDirectory(documentID: documentID, pageID: pageID)
        try FileManager.default.createDirectory(at: pageDirectory, withIntermediateDirectories: true)
        let document = ScanDocument(id: documentID, profile: profile)
        do {
            return try renderEditedPage(
                document: document,
                page: page,
                rotation: angle,
                crop: stored ?? PDFService.fullCrop,
                paperSize: .free,
                isEdited: false
            )
        } catch {
            try? FileManager.default.removeItem(at: pageDirectory)
            throw error
        }
    }

    /// Crea todas las páginas de una división. Si una falla, elimina las
    /// páginas ya creadas para no dejar restos en el borrador.
    func materializePages(
        documentID: UUID,
        profile: ScanProfile,
        sourceRelative: String,
        regions: [(rect: CGRect, rotation: Int)],
        progress: ((String) -> Void)? = nil
    ) throws -> [ScanPage] {
        var created: [ScanPage] = []
        do {
            for (index, region) in regions.enumerated() {
                progress?(L10n.t("Preparando la página %lld de %lld…", index + 1, regions.count))
                let page = try makeSplitPage(
                    documentID: documentID,
                    profile: profile,
                    sourceRelative: sourceRelative,
                    region: region.rect,
                    rotation: region.rotation
                )
                created.append(page)
            }
            return created
        } catch {
            for page in created {
                let pageDirectory = draftStore.pageDirectory(documentID: documentID, pageID: page.id)
                try? FileManager.default.removeItem(at: pageDirectory)
            }
            throw error
        }
    }

    // MARK: - Crear página PDF

    private func makePDFPage(
        documentID: UUID,
        pageID: UUID,
        pageDirectory: URL,
        image: CGImage,
        sourceRelative: String,
        crop: CGRect,
        profile: ScanProfile,
        paper: PaperSize
    ) throws -> ScanPage {
        let originalPDF = pageDirectory.appendingPathComponent("original.pdf")
        try? FileManager.default.removeItem(at: originalPDF)
        try PDFService.makePDF(from: image, dpi: profile.dpi, to: originalPDF)

        guard FileManager.default.fileExists(atPath: originalPDF.path) else {
            throw AppError.message(L10n.t("No se pudo crear el PDF de la página."))
        }

        let originalRelative = draftStore.relativePath(from: originalPDF, documentID: documentID)
        let storedCrop = storedCropRect(crop)
        return ScanPage(
            id: pageID,
            originalPDF: originalRelative,
            derivedPDF: originalRelative,
            sourceImage: sourceRelative,
            rotationDegrees: 0,
            cropNormalized: storedCrop,
            initialCropNormalized: storedCrop,
            initialRotationDegrees: 0,
            initialPaperSize: paper,
            text: nil,
            originalText: nil,
            paperSize: paper,
            isEdited: false,
            ocrState: profile.format.usesOCR ? .pending : .none,
            dpi: profile.dpi
        )
    }

    // MARK: - Crear página PNG

    private func makePNGPage(
        documentID: UUID,
        pageID: UUID,
        pageDirectory: URL,
        image: CGImage,
        sourceRelative: String,
        crop: CGRect,
        paper: PaperSize,
        dpi: Int
    ) throws -> ScanPage {
        let originalImage = pageDirectory.appendingPathComponent("original.png")
        let previewPDF = pageDirectory.appendingPathComponent("preview.pdf")
        try PDFService.writePNG(image, to: originalImage)
        try PDFService.makePDF(from: image, dpi: dpi, to: previewPDF)

        let originalRelative = draftStore.relativePath(from: originalImage, documentID: documentID)
        let previewRelative = draftStore.relativePath(from: previewPDF, documentID: documentID)
        let storedCrop = storedCropRect(crop)
        return ScanPage(
            id: pageID,
            derivedPDF: previewRelative,
            originalImage: originalRelative,
            image: originalRelative,
            sourceImage: sourceRelative,
            rotationDegrees: 0,
            cropNormalized: storedCrop,
            initialCropNormalized: storedCrop,
            initialRotationDegrees: 0,
            initialPaperSize: paper,
            paperSize: paper,
            isEdited: false,
            ocrState: .none,
            dpi: dpi
        )
    }

    // MARK: - Editar página

    /// Rota una página sin OCR. El recorte actual se transforma con la imagen.
    func rotatePage(
        document: ScanDocument,
        page: ScanPage,
        degrees: Int,
        progress: ((String) -> Void)? = nil
    ) throws -> ScanPage {
        let delta = normalizedDegrees(degrees)
        guard delta != 0 else { return page }
        let newRotation = normalizedDegrees(page.rotation + delta)
        let newCrop: CGRect?
        if page.sourceImage != nil {
            newCrop = rotatedCrop(page.cropNormalized, by: delta)
        } else {
            newCrop = page.cropNormalized
        }

        progress?("Rotando la página…")
        return try renderEditedPage(
            document: document,
            page: page,
            rotation: newRotation,
            crop: newCrop,
            paperSize: page.paperSize,
            isEdited: true
        )
    }

    /// Recorta desde el escaneo completo, no desde el recorte anterior.
    func cropPage(
        document: ScanDocument,
        page: ScanPage,
        normalizedRect: CGRect,
        progress: ((String) -> Void)? = nil
    ) throws -> ScanPage {
        progress?("Recortando la página…")
        let crop = clampedCrop(normalizedRect)
        let paper: PaperSize = isFullCrop(crop) ? .full : .free
        return try renderEditedPage(
            document: document,
            page: page,
            rotation: page.rotation,
            crop: crop,
            paperSize: paper,
            isEdited: true
        )
    }

    /// Recalcula el tamaño de una página ya escaneada desde el PNG completo.
    func changePaper(
        document: ScanDocument,
        page: ScanPage,
        paper: PaperSize,
        progress: ((String) -> Void)? = nil
    ) async throws -> ScanPage {
        guard let relative = page.sourceImage else {
            throw AppError.message(L10n.t("Este borrador se creó con una versión anterior y no guarda el escaneo completo. No se puede recuperar el espacio ya recortado; puedes ajustar el recorte sobre la imagen actual."))
        }
        let sourceURL = relativeURL(relative, documentID: document.id)
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw AppError.message(L10n.t("No se encontró el escaneo completo de esta página."))
        }

        let pageDirectory = draftStore.pageDirectory(documentID: document.id, pageID: page.id)
        progress?(L10n.t("Recalculando el tamaño…"))
        let crop = await paperCrop(
            paper: paper,
            sourceURL: sourceURL,
            dpi: page.dpi,
            rotation: page.rotation,
            pageDirectory: pageDirectory
        )
        return try renderEditedPage(
            document: document,
            page: page,
            rotation: page.rotation,
            crop: paper == .full ? nil : crop,
            paperSize: paper,
            isEdited: true
        )
    }

    func resetPage(document: ScanDocument, page: ScanPage) throws -> ScanPage {
        if page.sourceImage != nil {
            let paper = page.initialPaperSize ?? page.paperSize
            return try renderEditedPage(
                document: document,
                page: page,
                rotation: page.initialRotation,
                crop: page.initialCropNormalized,
                paperSize: paper,
                isEdited: false
            )
        }

        // Compatibilidad con borradores creados antes de guardar el escaneo completo.
        let pageDirectory = draftStore.pageDirectory(documentID: document.id, pageID: page.id)
        let version = UUID().uuidString

        if document.profile.format == .png {
            guard let originalImage = page.originalImage else { return page }
            let originalURL = relativeURL(originalImage, documentID: document.id)
            guard let image = PDFService.loadImage(at: originalURL) else {
                throw AppError.message(L10n.t("No se pudo recuperar la imagen original."))
            }
            let imageURL = pageDirectory.appendingPathComponent("image-\(version).png")
            let previewURL = pageDirectory.appendingPathComponent("preview-\(version).pdf")
            try PDFService.writePNG(image, to: imageURL)
            try PDFService.makePDF(from: image, dpi: page.dpi, to: previewURL)
            var updated = page
            updated.image = draftStore.relativePath(from: imageURL, documentID: document.id)
            updated.derivedPDF = draftStore.relativePath(from: previewURL, documentID: document.id)
            updated.isEdited = false
            updated.rotationDegrees = 0
            updated.cropNormalized = nil
            updated.paperSize = page.initialPaperSize ?? page.paperSize
            updated.ocrState = .none
            return updated
        }

        guard let originalPDF = page.originalPDF else { return page }
        let originalURL = relativeURL(originalPDF, documentID: document.id)
        let derivedURL = pageDirectory.appendingPathComponent("derived-\(version).pdf")
        try FileManager.default.copyItem(at: originalURL, to: derivedURL)

        var textPath: String? = nil
        if let originalText = page.originalText {
            let originalTextURL = relativeURL(originalText, documentID: document.id)
            if FileManager.default.fileExists(atPath: originalTextURL.path) {
                let textURL = pageDirectory.appendingPathComponent("text-\(version).txt")
                try FileManager.default.copyItem(at: originalTextURL, to: textURL)
                textPath = draftStore.relativePath(from: textURL, documentID: document.id)
            }
        }

        var updated = page
        updated.derivedPDF = draftStore.relativePath(from: derivedURL, documentID: document.id)
        updated.text = textPath
        updated.isEdited = false
        updated.rotationDegrees = 0
        updated.cropNormalized = nil
        updated.paperSize = page.initialPaperSize ?? page.paperSize
        updated.ocrState = page.ocrState == .failed ? .failed : (textPath == nil ? .none : .done)
        return updated
    }

    private func renderEditedPage(
        document: ScanDocument,
        page: ScanPage,
        rotation: Int,
        crop: CGRect?,
        paperSize: PaperSize,
        isEdited: Bool
    ) throws -> ScanPage {
        let pageDirectory = draftStore.pageDirectory(documentID: document.id, pageID: page.id)
        let version = UUID().uuidString
        let normalizedRotation = normalizedDegrees(rotation)
        let normalizedCrop = crop.map(clampedCrop)

        var image: CGImage?
        if let sourceRelative = page.sourceImage {
            let sourceURL = relativeURL(sourceRelative, documentID: document.id)
            guard let source = PDFService.loadImage(at: sourceURL) else {
                throw AppError.message(L10n.t("No se pudo leer el escaneo completo de esta página."))
            }
            image = normalizedRotation == 0
                ? source
                : PDFService.rotate(source, degrees: normalizedRotation)
        }

        if image == nil {
            // Página antigua sin PNG completo: se edita sobre la versión actual.
            if let imageRelative = page.image {
                image = PDFService.loadImage(at: relativeURL(imageRelative, documentID: document.id))
            } else if let pdfRelative = page.derivedPDF {
                image = PDFService.renderPage(
                    at: relativeURL(pdfRelative, documentID: document.id),
                    dpi: page.dpi
                )
            }
            if let current = image {
                let delta = normalizedDegrees(normalizedRotation - page.rotation)
                if delta != 0 {
                    image = PDFService.rotate(current, degrees: delta)
                }
            }
        }

        guard var current = image else {
            throw AppError.message(L10n.t("No se pudo preparar la imagen de la página."))
        }

        if let crop = normalizedCrop, !isFullCrop(crop) {
            guard let cropped = PDFService.crop(current, normalizedRect: crop) else {
                throw AppError.message(L10n.t("El recorte es demasiado pequeño."))
            }
            current = cropped
        }

        let derivedPDF = pageDirectory.appendingPathComponent("derived-\(version).pdf")
        let storedCrop = storedCropRect(normalizedCrop ?? PDFService.fullCrop)
        let ocrState: OCRState = document.profile.format.usesOCR ? .pending : .none

        if document.profile.format == .png {
            let imageURL = pageDirectory.appendingPathComponent("image-\(version).png")
            let previewURL = pageDirectory.appendingPathComponent("preview-\(version).pdf")
            try PDFService.writePNG(current, to: imageURL)
            try PDFService.makePDF(from: current, dpi: page.dpi, to: previewURL)
            return ScanPage(
                id: page.id,
                originalPDF: page.originalPDF,
                derivedPDF: draftStore.relativePath(from: previewURL, documentID: document.id),
                originalImage: page.originalImage,
                image: draftStore.relativePath(from: imageURL, documentID: document.id),
                sourceImage: page.sourceImage,
                rotationDegrees: normalizedRotation,
                cropNormalized: storedCrop,
                initialCropNormalized: page.initialCropNormalized,
                initialRotationDegrees: page.initialRotationDegrees,
                initialPaperSize: page.initialPaperSize,
                text: nil,
                originalText: page.originalText,
                paperSize: paperSize,
                createdAt: page.createdAt,
                isEdited: isEdited,
                ocrState: .none,
                dpi: page.dpi,
                groupID: page.groupID
            )
        }

        try PDFService.makePDF(from: current, dpi: page.dpi, to: derivedPDF)
        return ScanPage(
            id: page.id,
            originalPDF: page.originalPDF,
            derivedPDF: draftStore.relativePath(from: derivedPDF, documentID: document.id),
            originalImage: page.originalImage,
            image: page.image,
            sourceImage: page.sourceImage,
            rotationDegrees: normalizedRotation,
            cropNormalized: storedCrop,
            initialCropNormalized: page.initialCropNormalized,
            initialRotationDegrees: page.initialRotationDegrees,
            initialPaperSize: page.initialPaperSize,
            text: nil,
            originalText: page.originalText,
            paperSize: paperSize,
            createdAt: page.createdAt,
            isEdited: isEdited,
            ocrState: ocrState,
            dpi: page.dpi,
            groupID: page.groupID
        )
    }

    // MARK: - OCR al guardar

    /// Genera un PDF buscable para una página final y su texto.
    func createSearchablePage(
        from pdfURL: URL,
        dpi: Int,
        quality: Int,
        outputPDF: URL,
        outputTXT: URL
    ) async throws -> Bool {
        guard let image = PDFService.renderPage(at: pdfURL, dpi: dpi) else {
            return false
        }
        let pngURL = outputPDF.deletingPathExtension().appendingPathExtension("png")
        try PDFService.writePNG(image, to: pngURL)
        defer { try? FileManager.default.removeItem(at: pngURL) }

        let result = try await run(
            tools.ocr,
            arguments: [
                pngURL.path,
                outputPDF.path,
                "\(dpi)",
                outputTXT.path,
                "\(quality)"
            ]
        )
        return result.status == 0 && FileManager.default.fileExists(atPath: outputPDF.path)
    }

    // MARK: - Detección de recorte

    private func paperCrop(
        paper: PaperSize,
        sourceURL: URL,
        dpi: Int,
        rotation: Int,
        pageDirectory: URL
    ) async -> CGRect {
        guard let mode = paper.cropMode else {
            return PDFService.fullCrop
        }

        var inputURL = sourceURL
        var temporaryURL: URL?
        if normalizedDegrees(rotation) != 0 {
            guard let source = PDFService.loadImage(at: sourceURL),
                  let rotated = PDFService.rotate(source, degrees: rotation) else {
                return PDFService.fullCrop
            }
            let temporary = pageDirectory.appendingPathComponent("measure-\(UUID().uuidString).png")
            do {
                try PDFService.writePNG(rotated, to: temporary)
            } catch {
                return PDFService.fullCrop
            }
            inputURL = temporary
            temporaryURL = temporary
        }
        defer {
            if let temporaryURL {
                try? FileManager.default.removeItem(at: temporaryURL)
            }
        }

        let outputURL = pageDirectory.appendingPathComponent("measure-out-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        guard let result = try? await run(
            tools.crop,
            arguments: [
                inputURL.path,
                outputURL.path,
                mode,
                "\(dpi)",
                "auto",
                "--rect-only"
            ]
        ) else {
            return PDFService.fullCrop
        }
        guard result.status == 0,
              let rect = Self.parseNormalizedRect(from: result.output) else {
            return PDFService.fullCrop
        }
        return clampedCrop(rect)
    }

    static func parseNormalizedRect(from output: String) -> CGRect? {
        for line in output.split(separator: "\n") {
            guard line.hasPrefix("RECT ") else { continue }
            let values = line.split(separator: " ").dropFirst().compactMap { Double($0) }
            guard values.count == 4 else { continue }
            return CGRect(
                x: values[0],
                y: values[1],
                width: values[2],
                height: values[3]
            )
        }
        return nil
    }

    private func croppedImage(_ image: CGImage, normalizedRect: CGRect) -> CGImage {
        let crop = clampedCrop(normalizedRect)
        guard !isFullCrop(crop) else { return image }
        return PDFService.crop(image, normalizedRect: crop) ?? image
    }

    private func clampedCrop(_ rect: CGRect) -> CGRect {
        let x = min(max(rect.minX, 0), 1)
        let y = min(max(rect.minY, 0), 1)
        let maxX = min(max(rect.maxX, x), 1)
        let maxY = min(max(rect.maxY, y), 1)
        guard maxX - x >= 0.01, maxY - y >= 0.01 else {
            return PDFService.fullCrop
        }
        return CGRect(x: x, y: y, width: maxX - x, height: maxY - y)
    }

    private func storedCropRect(_ rect: CGRect) -> CGRect? {
        let crop = clampedCrop(rect)
        return isFullCrop(crop) ? nil : crop
    }

    private func isFullCrop(_ rect: CGRect) -> Bool {
        rect.minX <= 0.001 && rect.minY <= 0.001
            && rect.width >= 0.998 && rect.height >= 0.998
    }

    private func normalizedDegrees(_ degrees: Int) -> Int {
        ((degrees % 360) + 360) % 360
    }

    /// Transforma un recorte al girar la página. Grados positivos = horario.
    private func rotatedCrop(_ rect: CGRect?, by degrees: Int) -> CGRect? {
        guard let rect, !isFullCrop(rect) else { return rect }
        switch normalizedDegrees(degrees) {
        case 90:
            return CGRect(
                x: 1 - rect.maxY,
                y: rect.minX,
                width: rect.height,
                height: rect.width
            )
        case 180:
            return CGRect(
                x: 1 - rect.maxX,
                y: 1 - rect.maxY,
                width: rect.width,
                height: rect.height
            )
        case 270:
            return CGRect(
                x: rect.minY,
                y: 1 - rect.maxX,
                width: rect.height,
                height: rect.width
            )
        default:
            return rect
        }
    }

    private func relativeURL(_ relativePath: String, documentID: UUID) -> URL {
        draftStore.fileURL(relativePath, documentID: documentID)
    }

    // MARK: - Conexión del escáner

    /// Comprueba la conexión escaneando una página pequeña a 75 ppp y la descarta.
    func testConnection(connection: ScannerConnection, ipAddress: String) async throws -> String {
        let trimmed = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        var arguments: [String] = []

        switch connection {
        case .usb:
            break
        case .wifi:
            guard ScannerSettings.isValidIPv4(trimmed) else {
                throw AppError.message(L10n.t("Escribe una dirección IP válida, por ejemplo 192.168.1.100."))
            }
            arguments += ["-d", "hpaio:/net/Deskjet_F4500_series?ip=\(trimmed)"]
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("escanear-prueba-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        arguments += ["-m", "Gray", "-r", "75", "-o", outputURL.path]
        let result = try await run(tools.scan, arguments: arguments)
        guard result.status == 0, FileManager.default.fileExists(atPath: outputURL.path) else {
            throw AppError.tool("hp-scan", result.status, result.output)
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int) ?? 0
        guard size > 0 else {
            throw AppError.message(L10n.t("El escáner respondió, pero no devolvió ninguna imagen."))
        }

        return connection == .usb
            ? L10n.t("El escáner USB responde correctamente.")
            : L10n.t("El escáner WiFi responde correctamente en %@.", trimmed)
    }

    private func scanArguments(mode: String, dpi: Int, output: URL) throws -> [String] {
        var arguments: [String] = []
        if settings.connection == .wifi {
            guard let uri = settings.deviceURI else {
                throw AppError.message(L10n.t("El escaneo por WiFi necesita una IP válida. Configúrala en el menú Escáner > Conexión del escáner…"))
            }
            arguments += ["-d", uri]
        }
        arguments += ["-m", mode, "-r", "\(dpi)", "-o", output.path]
        return arguments
    }

    // MARK: - Ejecutar herramientas

    /// Elimina logs temporales antiguos que puedan haber quedado tras un cierre
    /// inesperado. No contienen contraseñas, pero sí rutas/IP del escáner.
    static func cleanupTemporaryLogs() {
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        guard let items = try? fm.contentsOfDirectory(
            at: fm.temporaryDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for item in items where item.lastPathComponent.hasPrefix("escanear-tool-") && item.pathExtension == "log" {
            guard let modified = try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  modified < cutoff else { continue }
            try? fm.removeItem(at: item)
        }
    }

    private struct ToolResult {
        var status: Int32
        var output: String
    }

    private func run(_ executable: URL, arguments: [String]) async throws -> ToolResult {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw AppError.message(L10n.t("No se encontró la herramienta %@.", executable.lastPathComponent))
        }
        let logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("escanear-tool-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        guard let logHandle = try? FileHandle(forWritingTo: logURL) else {
            throw AppError.message(L10n.t("No se pudo preparar la salida de %@.", executable.lastPathComponent))
        }
        defer {
            try? logHandle.close()
            try? FileManager.default.removeItem(at: logURL)
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                process.standardOutput = logHandle
                process.standardError = logHandle
                // net-snmp busca MIBs al abrir el escáner de red. Sin MIBs
                // instalados solo escribe avisos; MIBS vacío los silencia.
                var environment = ProcessInfo.processInfo.environment
                environment["MIBS"] = ""
                process.environment = environment
                do {
                    try process.run()
                    process.waitUntilExit()
                    let data = (try? Data(contentsOf: logURL)) ?? Data()
                    let output = String(data: data, encoding: .utf8) ?? ""
                    continuation.resume(returning: ToolResult(status: process.terminationStatus, output: output))
                } catch {
                    continuation.resume(throwing: AppError.message(L10n.t("No se pudo ejecutar %@: %@", executable.lastPathComponent, error.localizedDescription)))
                }
            }
        }
    }
}
