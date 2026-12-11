import Foundation
import AppKit
import Combine

@MainActor
final class DocumentSession: ObservableObject {
    @Published private(set) var document: ScanDocument
    @Published var selectedPageID: UUID?
    @Published private(set) var isScanning = false
    @Published private(set) var scanProgress: String?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var autosaveError: String?
    @Published private(set) var draftSize: Int64 = 0

    let directory: URL
    private let draftStore: DraftStore
    private let scanner: ScannerService
    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private let undoLimit = 60

    private struct Snapshot {
        var pages: [ScanPage]
        var groups: [ScanGroup]?
        var selectedPageID: UUID?
    }

    init(
        document: ScanDocument,
        directory: URL,
        draftStore: DraftStore = DraftStore(),
        scanner: ScannerService? = nil
    ) {
        self.document = document
        self.directory = directory
        self.draftStore = draftStore
        self.scanner = scanner ?? ScannerService(draftStore: draftStore)
        self.selectedPageID = document.pages.first?.id
        self.draftSize = draftStore.size(of: directory)
        refreshUndoState()
    }

    static func create(profile: ScanProfile) throws -> DocumentSession {
        let document = ScanDocument(profile: profile)
        let store = DraftStore()
        let directory = try store.createDraft(document)
        return DocumentSession(document: document, directory: directory, draftStore: store)
    }

    static func recover(summary: DraftSummary) throws -> DocumentSession {
        let store = DraftStore()
        let document = try store.load(from: summary.directory)
        return DocumentSession(document: document, directory: summary.directory, draftStore: store)
    }

    var pages: [ScanPage] { document.pages }
    var pageCount: Int { document.pages.count }
    var profile: ScanProfile { document.profile }
    var canAddPages: Bool { document.canAddPages }
    var isBatch: Bool { document.isBatch }
    var documentCount: Int { document.documentCount }

    /// Páginas agrupadas por documento. En un documento normal hay una sola
    /// parte con `group == nil`.
    var parts: [ScanPart] {
        guard let groups = document.groups, !groups.isEmpty else {
            return [ScanPart(id: document.id, group: nil, pages: document.pages)]
        }
        let valid = Set(groups.map(\.id))
        var result = groups.map { group in
            ScanPart(
                id: group.id,
                group: group,
                pages: document.pages.filter { $0.groupID == group.id }
            )
        }
        // Páginas antiguas o con un grupo perdido no deben desaparecer.
        let orphans = document.pages.filter {
            guard let groupID = $0.groupID else { return true }
            return !valid.contains(groupID)
        }
        if !orphans.isEmpty {
            result.append(
                ScanPart(id: document.id, group: nil, pages: orphans)
            )
        }
        return result
    }

    var selectedPage: ScanPage? {
        guard let id = selectedPageID else { return nil }
        return document.pages.first { $0.id == id }
    }

    var currentPart: ScanPart? {
        guard let id = selectedPageID else { return nil }
        return parts.first { part in part.pages.contains { $0.id == id } }
    }

    var currentPageInPart: Int? {
        guard let id = selectedPageID, let part = currentPart else { return nil }
        return part.pages.firstIndex { $0.id == id }.map { $0 + 1 }
    }

    var currentLocationTitle: String {
        if isBatch, let part = currentPart, let number = currentPageInPart {
            return L10n.t("%@ · Página %lld", part.title, number)
        }
        return L10n.t("Página %lld", currentPageNumber ?? 0)
    }

    var navigationTitle: String {
        if isBatch {
            return documentCount == 1
                ? L10n.t("Lote — 1 documento · %lld páginas", pageCount)
                : L10n.t("Lote — %lld documentos · %lld páginas", documentCount, pageCount)
        }
        return pageCount == 1
            ? L10n.t("Documento — 1 página")
            : L10n.t("Documento — %lld páginas", pageCount)
    }

    var selectedPageIndex: Int? {
        guard let id = selectedPageID else { return nil }
        return document.pages.firstIndex { $0.id == id }
    }

    var currentPageNumber: Int? {
        guard let index = selectedPageIndex else { return nil }
        return index + 1
    }

    func selectPage(_ id: UUID?) {
        selectedPageID = id
    }

    func groupTitle(for page: ScanPage) -> String? {
        guard let groupID = page.groupID,
              let group = document.groups?.first(where: { $0.id == groupID }) else {
            return nil
        }
        return group.title
    }

    func renameGroup(_ id: UUID, title: String) {
        guard var groups = document.groups,
              let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        document.groups = groups
        touch()
        autosave()
    }

    func deleteGroup(_ id: UUID) {
        guard let groups = document.groups,
              let index = groups.firstIndex(where: { $0.id == id }) else { return }
        pushUndo()
        let removedIDs = document.pages.filter { $0.groupID == id }.map(\.id)
        document.pages.removeAll { $0.groupID == id }
        var updated = groups
        updated.remove(at: index)
        document.groups = updated.isEmpty ? nil : updated
        if let selectedPageID, removedIDs.contains(selectedPageID) {
            self.selectedPageID = document.pages.first?.id
        }
        touch()
        autosave()
    }

    func pageURL(_ page: ScanPage) -> URL? {
        if let relative = page.derivedPDF {
            return draftStore.fileURL(relative, documentID: document.id)
        }
        if let relative = page.image {
            return draftStore.fileURL(relative, documentID: document.id)
        }
        return nil
    }

    func imageURL(_ page: ScanPage) -> URL? {
        guard let relative = page.image else { return nil }
        return draftStore.fileURL(relative, documentID: document.id)
    }

    func sourceURL(_ page: ScanPage) -> URL? {
        guard let relative = page.sourceImage else { return nil }
        return draftStore.fileURL(relative, documentID: document.id)
    }

    private func outputFiles(of page: ScanPage) -> [String] {
        if document.isPNG {
            return [page.image].compactMap { $0 }
        }
        return [page.derivedPDF].compactMap { $0 }
    }

    func fileSize(of page: ScanPage) -> Int64 {
        var total: Int64 = 0
        for relative in outputFiles(of: page) {
            let url = draftStore.fileURL(relative, documentID: document.id)
            if let value = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(value)
            }
        }
        return total
    }

    var estimatedOutputSize: Int64 {
        document.pages.reduce(0) { $0 + fileSize(of: $1) }
    }

    // MARK: - Escanear y añadir

    func addScannedPage(paper: PaperSize, insertAfter: UUID? = nil) async throws {
        guard !isScanning else { return }
        guard canAddPages else {
            throw AppError.message("Los documentos PNG solo pueden tener una imagen. Guarda esta y crea otro documento.")
        }

        isScanning = true
        scanProgress = L10n.t("Preparando el escáner…")
        defer {
            isScanning = false
            scanProgress = nil
        }

        let page = try await scanner.scanPage(
            documentID: document.id,
            profile: document.profile,
            paper: paper
        ) { [weak self] message in
            self?.scanProgress = message
        }

        let targetGroup: UUID?
        if let anchor = insertAfter,
           let anchorPage = document.pages.first(where: { $0.id == anchor }) {
            targetGroup = anchorPage.groupID
        } else if isBatch {
            targetGroup = selectedPage?.groupID ?? document.groups?.first?.id
        } else {
            targetGroup = nil
        }
        addScannedPages([page], groupID: targetGroup, insertAfter: insertAfter)
    }

    /// Añade varias páginas con un solo paso de deshacer. Es la operación que
    /// usa “Escanear y dividir”.
    func addScannedPages(
        _ pages: [ScanPage],
        groupID: UUID? = nil,
        insertAfter: UUID? = nil
    ) {
        guard !pages.isEmpty else { return }
        pushUndo()

        let prepared: [ScanPage]
        if isBatch, let groupID {
            prepared = pages.map { page in
                var copy = page
                copy.groupID = groupID
                return copy
            }
        } else {
            prepared = pages
        }

        let insertion: Int
        if let anchor = insertAfter,
           let index = document.pages.firstIndex(where: { $0.id == anchor }) {
            insertion = index + 1
        } else if isBatch,
                  let groupID,
                  let last = document.pages.lastIndex(where: { $0.groupID == groupID }) {
            insertion = last + 1
        } else {
            insertion = document.pages.count
        }

        document.pages.insert(contentsOf: prepared, at: min(max(0, insertion), document.pages.count))
        selectedPageID = prepared.first?.id
        touch()
        autosave()
    }

    func replacePage(_ pageID: UUID, paper: PaperSize) async throws {
        guard !isScanning else { return }
        guard let index = document.pages.firstIndex(where: { $0.id == pageID }) else {
            throw AppError.message(L10n.t("No se encontró la página que quieres reemplazar."))
        }

        isScanning = true
        scanProgress = L10n.t("Preparando el escáner…")
        defer {
            isScanning = false
            scanProgress = nil
        }

        let page = try await scanner.scanPage(
            documentID: document.id,
            profile: document.profile,
            paper: paper
        ) { [weak self] message in
            self?.scanProgress = message
        }

        pushUndo()
        var replacement = page
        replacement.groupID = document.pages[index].groupID
        document.pages[index] = replacement
        selectedPageID = replacement.id
        touch()
        autosave()
    }

    // MARK: - Páginas

    func deletePage(_ pageID: UUID) {
        guard let index = document.pages.firstIndex(where: { $0.id == pageID }) else { return }
        let groupID = document.pages[index].groupID
        pushUndo()
        document.pages.remove(at: index)
        if document.pages.isEmpty {
            selectedPageID = nil
        } else if selectedPageID == pageID {
            selectedPageID = document.pages[min(index, document.pages.count - 1)].id
        }
        // Un documento del lote sin páginas deja de existir, igual que una
        // carpeta vacía al guardar.
        if isBatch, let groupID,
           !document.pages.contains(where: { $0.groupID == groupID }) {
            var groups = document.groups ?? []
            groups.removeAll { $0.id == groupID }
            document.groups = groups.isEmpty ? nil : groups
        }
        touch()
        autosave()
    }

    func movePage(_ pageID: UUID, to destination: Int) {
        guard let source = document.pages.firstIndex(where: { $0.id == pageID }) else { return }
        var target = max(0, min(destination, document.pages.count - 1))

        // Dentro de un lote, una página no puede salir de su documento con
        // un arrastre. Para moverla de documento hace falta una acción
        // explícita, que llegará más adelante.
        if isBatch, let groupID = document.pages[source].groupID {
            let indices = document.pages.indices.filter { document.pages[$0].groupID == groupID }
            if let first = indices.first, let last = indices.last {
                target = max(first, min(target, last))
            }
        }

        guard source != target else { return }
        pushUndo()
        let page = document.pages.remove(at: source)
        document.pages.insert(page, at: target)
        selectedPageID = pageID
        touch()
        autosave()
    }

    func moveSelected(by offset: Int) {
        guard let index = selectedPageIndex else { return }
        let target = index + offset
        guard target >= 0, target < document.pages.count else { return }
        movePage(document.pages[index].id, to: target)
    }

    func rotateSelected(degrees: Int) async throws {
        guard let page = selectedPage else { return }
        guard !isScanning else { return }
        isScanning = true
        scanProgress = L10n.t("Rotando la página…")
        defer {
            isScanning = false
            scanProgress = nil
        }

        let updated = try scanner.rotatePage(
            document: document,
            page: page,
            degrees: degrees
        ) { [weak self] message in
            self?.scanProgress = message
        }
        pushUndo()
        replace(page, with: updated)
    }

    func applyCrop(pageID: UUID, normalizedRect: CGRect) async throws {
        guard let page = document.pages.first(where: { $0.id == pageID }) else { return }
        guard !isScanning else { return }
        isScanning = true
        scanProgress = L10n.t("Recortando la página…")
        defer {
            isScanning = false
            scanProgress = nil
        }

        let updated = try scanner.cropPage(
            document: document,
            page: page,
            normalizedRect: normalizedRect
        ) { [weak self] message in
            self?.scanProgress = message
        }
        pushUndo()
        replace(page, with: updated)
    }

    func changePaperSize(pageID: UUID, paper: PaperSize) async throws {
        guard let page = document.pages.first(where: { $0.id == pageID }) else { return }
        guard !isScanning else { return }
        isScanning = true
        scanProgress = L10n.t("Cambiando el tamaño…")
        defer {
            isScanning = false
            scanProgress = nil
        }

        let updated = try await scanner.changePaper(
            document: document,
            page: page,
            paper: paper
        ) { [weak self] message in
            self?.scanProgress = message
        }
        pushUndo()
        replace(page, with: updated)
    }

    func resetPage(_ pageID: UUID) throws {
        guard let page = document.pages.first(where: { $0.id == pageID }) else { return }
        let updated = try scanner.resetPage(document: document, page: page)
        pushUndo()
        replace(page, with: updated)
    }

    private func replace(_ page: ScanPage, with updated: ScanPage) {
        guard let index = document.pages.firstIndex(where: { $0.id == page.id }) else { return }
        document.pages[index] = updated
        selectedPageID = updated.id
        touch()
        autosave()
    }

    // MARK: - Deshacer / rehacer

    private func snapshot() -> Snapshot {
        Snapshot(
            pages: document.pages,
            groups: document.groups,
            selectedPageID: selectedPageID
        )
    }

    private func pushUndo() {
        undoStack.append(snapshot())
        if undoStack.count > undoLimit {
            undoStack.removeFirst(undoStack.count - undoLimit)
        }
        redoStack.removeAll()
        refreshUndoState()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot())
        document.pages = previous.pages
        document.groups = previous.groups
        selectedPageID = previous.selectedPageID
        touch()
        autosave()
        refreshUndoState()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot())
        document.pages = next.pages
        document.groups = next.groups
        selectedPageID = next.selectedPageID
        touch()
        autosave()
        refreshUndoState()
    }

    private func refreshUndoState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    // MARK: - Guardar

    private func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH.mm.ss"
        return formatter.string(from: Date())
    }

    private func uniqueURL(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let base = url.deletingPathExtension()
        let ext = url.pathExtension
        var index = 2
        while true {
            let candidate = base.appendingPathExtension("\(index)").appendingPathExtension(ext)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
    }

    var outputFileName: String {
        let stamp = timestamp()
        if document.isPNG {
            return "\(L10n.t("escaneo"))_\(stamp)_\(document.profile.dpi)dpi.png"
        }
        if document.pages.count == 1 {
            return "\(L10n.t("escaneo"))_\(stamp)_\(document.profile.dpi)dpi.pdf"
        }
        return "\(L10n.t("documento"))_\(stamp).pdf"
    }

    var outputFileExtension: String {
        document.isPNG ? "png" : "pdf"
    }

    func outputFileName(for part: ScanPart) -> String {
        guard isBatch, part.group != nil else { return outputFileName }
        return "\(safeFileName(part.title)).\(outputFileExtension)"
    }

    func estimatedOutputSize(for part: ScanPart) -> Int64 {
        part.pages.reduce(0) { $0 + fileSize(of: $1) }
    }

    private func safeFileName(_ title: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = title
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? L10n.t("documento") : String(cleaned.prefix(80))
    }

    func finalPreview() throws -> URL {
        guard !isBatch else {
            throw AppError.message(L10n.t("En un lote cada documento se guarda por separado. Usa Guardar todo."))
        }
        guard !document.pages.isEmpty else {
            throw AppError.message(L10n.t("Todavía no hay páginas."))
        }
        let previewURL = directory.appendingPathComponent("preview.pdf")
        try? FileManager.default.removeItem(at: previewURL)
        let urls = document.pages.compactMap { page -> URL? in
            guard let relative = page.derivedPDF else { return nil }
            return draftStore.fileURL(relative, documentID: document.id)
        }
        guard urls.count == document.pages.count else {
            throw AppError.message(L10n.t("Falta el PDF de alguna página."))
        }
        try PDFService.merge(urls, to: previewURL)
        return previewURL
    }

    func save(progress: ((String) -> Void)? = nil) async throws -> URL {
        if isBatch {
            guard let first = try await saveAll(progress: progress).first else {
                throw AppError.message(L10n.t("Todavía no hay páginas para guardar."))
            }
            return first
        }
        guard !document.pages.isEmpty else {
            throw AppError.message(L10n.t("Todavía no hay páginas para guardar."))
        }
        try AppPaths.ensureDirectories()
        let stamp = timestamp()
        let name: String
        if document.isPNG {
            name = "\(L10n.t("escaneo"))_\(stamp)_\(document.profile.dpi)dpi.png"
        } else if document.pages.count == 1 {
            name = "\(L10n.t("escaneo"))_\(stamp)_\(document.profile.dpi)dpi.pdf"
        } else {
            name = "\(L10n.t("documento"))_\(stamp).pdf"
        }
        let finalURL = uniqueURL(AppPaths.scans.appendingPathComponent(name))
        do {
            try await export(pages: document.pages, to: finalURL, progress: progress)
        } catch {
            try? FileManager.default.removeItem(at: finalURL)
            try? FileManager.default.removeItem(
                at: finalURL.deletingPathExtension().appendingPathExtension("txt")
            )
            throw error
        }
        try? draftStore.deleteDirectory(directory)
        return finalURL
    }

    /// Guarda un archivo por cada documento del lote. Si algo falla, elimina
    /// los archivos ya creados y conserva el borrador para reintentar.
    func saveAll(progress: ((String) -> Void)? = nil) async throws -> [URL] {
        guard isBatch else {
            return [try await save(progress: progress)]
        }
        let exportable = parts.filter { !$0.pages.isEmpty }
        guard !exportable.isEmpty else {
            throw AppError.message(L10n.t("Todavía no hay páginas para guardar."))
        }
        try AppPaths.ensureDirectories()

        var created: [URL] = []
        var saved: [URL] = []
        do {
            for (index, part) in exportable.enumerated() {
                let fileName = outputFileName(for: part)
                let target = uniqueURL(AppPaths.scans.appendingPathComponent(fileName))
                progress?(L10n.t("Guardando “%@” (%lld de %lld)…", part.title, index + 1, exportable.count))
                created.append(target)
                try await export(pages: part.pages, to: target) { message in
                    progress?("\(part.title) · \(message)")
                }
                saved.append(target)
                let txt = target.deletingPathExtension().appendingPathExtension("txt")
                if FileManager.default.fileExists(atPath: txt.path) {
                    created.append(txt)
                }
            }
        } catch {
            for url in created {
                try? FileManager.default.removeItem(at: url)
                try? FileManager.default.removeItem(
                    at: url.deletingPathExtension().appendingPathExtension("txt")
                )
            }
            throw error
        }

        try? draftStore.deleteDirectory(directory)
        return saved
    }

    private func export(
        pages: [ScanPage],
        to finalURL: URL,
        progress: ((String) -> Void)? = nil
    ) async throws {
        guard !pages.isEmpty else {
            throw AppError.message(L10n.t("Todavía no hay páginas para guardar."))
        }

        if document.isPNG {
            guard pages.count == 1,
                  let page = pages.first,
                  let imageURL = imageURL(page) else {
                throw AppError.message(L10n.t("No se encontró la imagen PNG."))
            }
            progress?(L10n.t("Guardando la imagen…"))
            try FileManager.default.copyItem(at: imageURL, to: finalURL)
        } else {
            let temporaryDirectory = directory.appendingPathComponent("save-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

            var urls: [URL] = []
            var pageTexts: [String] = []

            for (index, page) in pages.enumerated() {
                guard let relative = page.derivedPDF else {
                    throw AppError.message(L10n.t("Falta el PDF de la página %lld.", index + 1))
                }
                let derivedURL = draftStore.fileURL(relative, documentID: document.id)

                if document.profile.format.usesOCR {
                    progress?(L10n.t("Aplicando OCR a la página %lld de %lld…", index + 1, pages.count))
                    let ocrPDF = temporaryDirectory.appendingPathComponent("page-\(index + 1).pdf")
                    let ocrTXT = temporaryDirectory.appendingPathComponent("page-\(index + 1).txt")
                    var usedOCR = false
                    do {
                        usedOCR = try await scanner.createSearchablePage(
                            from: derivedURL,
                            dpi: page.dpi,
                            quality: document.profile.quality,
                            outputPDF: ocrPDF,
                            outputTXT: ocrTXT
                        )
                    } catch {
                        usedOCR = false
                    }
                    if usedOCR {
                        urls.append(ocrPDF)
                        if let text = try? String(contentsOf: ocrTXT, encoding: .utf8) {
                            pageTexts.append(text)
                        } else {
                            pageTexts.append("")
                        }
                    } else {
                        urls.append(derivedURL)
                        pageTexts.append("")
                    }
                } else {
                    urls.append(derivedURL)
                    pageTexts.append("")
                }
            }

            guard urls.count == pages.count else {
                throw AppError.message(L10n.t("Falta el PDF de alguna página."))
            }
            progress?(L10n.t("Uniendo las páginas…"))
            try PDFService.merge(urls, to: finalURL)

            if document.profile.format.wantsTXT {
                var text = ""
                for index in pageTexts.indices {
                    text += L10n.t("Página %lld", index + 1) + "\n\n"
                    let pageText = pageTexts[index]
                    text += pageText
                    if !pageText.hasSuffix("\n") { text += "\n" }
                    text += "\n"
                }
                let txtURL = finalURL.deletingPathExtension().appendingPathExtension("txt")
                try text.write(to: txtURL, atomically: true, encoding: .utf8)
                secureFile(txtURL)
            }
        }

        secureFile(finalURL)
    }

    private func secureFile(_ url: URL) {
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: url.path
        )
    }

    func autosave() {
        document.modifiedAt = Date()
        do {
            try draftStore.save(document, in: directory)
            autosaveError = nil
            draftSize = draftStore.size(of: directory)
        } catch {
            autosaveError = error.localizedDescription
        }
    }

    func discardDraft() throws {
        try draftStore.deleteDirectory(directory)
    }

    private func touch() {
        document.modifiedAt = Date()
    }
}
