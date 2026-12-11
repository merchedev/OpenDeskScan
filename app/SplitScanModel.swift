import Foundation
import AppKit
import Combine

enum SplitDestination: String, CaseIterable, Identifiable {
    case singleDocument
    case separateDocuments

    var id: String { rawValue }

    var title: String {
        switch self {
        case .singleDocument: return L10n.t("Un documento")
        case .separateDocuments: return L10n.t("Documentos separados")
        }
    }

    var shortDescription: String {
        switch self {
        case .singleDocument: return L10n.t("Todas las áreas serán páginas del mismo documento.")
        case .separateDocuments: return L10n.t("Cada área será un archivo independiente.")
        }
    }
}

enum SplitScanTarget {
    case newDocument
    case existingDocument(DocumentSession)
}

struct SplitRegion: Identifiable, Equatable {
    var id: UUID = UUID()
    var rect: CGRect
    var rotation: Int = 0
}

@MainActor
final class SplitScanModel: ObservableObject {
    enum Phase: Equatable {
        case scanning
        case ready
        case failed(String)
    }

    let profile: ScanProfile
    let target: SplitScanTarget
    let sourceURL: URL
    let sourceRelative: String?
    let splitDirectory: URL

    @Published private(set) var phase: Phase = .scanning
    @Published private(set) var regions: [SplitRegion] = []
    @Published var selectedRegionID: UUID?
    @Published var destination: SplitDestination = .singleDocument
    @Published private(set) var progress: String?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var didEdit = false
    @Published private(set) var detectionFoundMultiple = false
    @Published private(set) var previewImage: NSImage?
    @Published private(set) var sourcePixelSize: CGSize = .zero
    @Published var isApplying = false
    @Published var applyProgress: String?

    private var analysis: ScanSplitAnalysis?
    private var previewCGImage: CGImage?
    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var interactiveSnapshot: Snapshot?
    private let imageCache = NSCache<NSString, NSImage>()
    private let undoLimit = 60
    private var started = false

    private struct Snapshot {
        var regions: [SplitRegion]
        var selected: UUID?
    }

    init(profile: ScanProfile, target: SplitScanTarget) {
        self.profile = profile
        self.target = target
        imageCache.countLimit = 40

        let identifier = UUID().uuidString
        switch target {
        case .newDocument:
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("OpenDeskScan-Split-\(identifier)", isDirectory: true)
            self.splitDirectory = directory
            self.sourceRelative = nil
        case .existingDocument(let session):
            let suffix = "split/\(identifier)"
            let directory = AppPaths.draftDirectory(for: session.document.id)
                .appendingPathComponent(suffix, isDirectory: true)
            self.splitDirectory = directory
            self.sourceRelative = "\(suffix)/source.png"
        }
        self.sourceURL = splitDirectory.appendingPathComponent("source.png")
    }

    // MARK: - Ciclo de vida

    func start() async {
        guard !started else { return }
        started = true
        await runScan()
    }

    func rescan() async {
        guard !isApplying else { return }
        cleanup()
        regions = []
        selectedRegionID = nil
        previewImage = nil
        previewCGImage = nil
        analysis = nil
        sourcePixelSize = .zero
        undoStack.removeAll()
        redoStack.removeAll()
        interactiveSnapshot = nil
        imageCache.removeAllObjects()
        refreshUndoState()
        didEdit = false
        detectionFoundMultiple = false
        phase = .scanning
        await runScan()
    }

    private func runScan() async {
        phase = .scanning
        progress = L10n.t("Preparando el escáner…")
        do {
            try FileManager.default.createDirectory(at: splitDirectory, withIntermediateDirectories: true)
            #if ESCANEAR_TESTING
            if let testSource = ProcessInfo.processInfo.environment["ESCANEAR_SPLIT_SOURCE"],
               !testSource.isEmpty {
                try? FileManager.default.removeItem(at: sourceURL)
                try FileManager.default.copyItem(
                    at: URL(fileURLWithPath: testSource),
                    to: sourceURL
                )
            } else {
                try await ScannerService().scanFullPlaten(to: sourceURL, profile: profile) { [weak self] message in
                    self?.progress = message
                }
            }
            #else
            try await ScannerService().scanFullPlaten(to: sourceURL, profile: profile) { [weak self] message in
                self?.progress = message
            }
            #endif

            guard let size = PDFService.imagePixelSize(at: sourceURL) else {
                throw AppError.message(L10n.t("No se pudo leer la imagen escaneada."))
            }
            sourcePixelSize = size
            progress = L10n.t("Buscando áreas…")

            let source = sourceURL
            let preview = await Task.detached(priority: .userInitiated) {
                PDFService.loadImage(at: source, maxPixelWidth: 2400)
            }.value
            guard let preview else {
                throw AppError.message(L10n.t("No se pudo leer la imagen escaneada."))
            }
            previewCGImage = preview
            previewImage = NSImage(cgImage: preview, size: NSSize(width: preview.width, height: preview.height))

            let analysis = await Task.detached(priority: .userInitiated) {
                ScanSplitAnalysis(image: preview)
            }.value
            self.analysis = analysis

            let proposed = analysis?.proposedRegions() ?? []
            detectionFoundMultiple = proposed.count > 1
            var detected = proposed.map { SplitRegion(rect: clamp($0)) }
            if detected.isEmpty {
                detected = [SplitRegion(rect: CGRect(x: 0.02, y: 0.02, width: 0.96, height: 0.96))]
            }
            regions = detected
            selectedRegionID = regions.first?.id
            imageCache.removeAllObjects()
            if profile.format == .png, regions.count > 1 {
                destination = .separateDocuments
            } else {
                destination = .singleDocument
            }
            if case .existingDocument = target {
                destination = .singleDocument
            }
            #if ESCANEAR_TESTING
            if ProcessInfo.processInfo.environment["ESCANEAR_SPLIT_DESTINATION"] == "separate",
               availableDestinations.contains(.separateDocuments) {
                destination = .separateDocuments
            }
            #endif
            undoStack.removeAll()
            redoStack.removeAll()
            refreshUndoState()
            didEdit = false
            phase = .ready
            progress = nil
        } catch {
            phase = .failed(error.localizedDescription)
            progress = nil
        }
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: splitDirectory)
    }

    static func cleanupTemporaryDirectories() {
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        guard let items = try? fm.contentsOfDirectory(
            at: fm.temporaryDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for item in items where item.lastPathComponent.hasPrefix("OpenDeskScan-Split-") {
            guard let modified = try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  modified < cutoff else { continue }
            try? fm.removeItem(at: item)
        }
    }

    // MARK: - Destino

    var availableDestinations: [SplitDestination] {
        if case .existingDocument = target {
            return [.singleDocument]
        }
        if !supportsSingleDocument {
            return [.separateDocuments]
        }
        return [.singleDocument, .separateDocuments]
    }

    var supportsSingleDocument: Bool {
        !(profile.format == .png && regions.count > 1)
    }

    var destinationExplanation: String {
        let count = regions.count
        switch target {
        case .existingDocument(let session):
            if session.isBatch, let part = session.currentPart?.group?.title {
                return count == 1
                    ? L10n.t("Se añadirá 1 página al final de “%@”.", part)
                    : L10n.t("Se añadirán %lld páginas al final de “%@”.", count, part)
            }
            return count == 1
                ? L10n.t("Se añadirá 1 página al final del documento.")
                : L10n.t("Se añadirán %lld páginas al final del documento.", count)
        case .newDocument:
            if destination == .separateDocuments {
                return count == 1
                    ? L10n.t("Se creará 1 documento. Podrás revisarlo y renombrarlo antes de guardar.")
                    : L10n.t("Se crearán %lld documentos. Podrás revisarlos y renombrarlos antes de guardar.", count)
            }
            if profile.format == .png {
                return L10n.t("Se guardará una imagen PNG.")
            }
            return count == 1
                ? L10n.t("Se creará un documento de 1 página.")
                : L10n.t("Se creará un documento de %lld páginas.", count)
        }
    }

    var summaryText: String {
        guard phase == .ready else { return "" }
        guard !regions.isEmpty else { return L10n.t("Sin áreas") }
        let count = regions.count
        if case .existingDocument = target {
            return count == 1
                ? L10n.t("1 área · 1 página nueva")
                : L10n.t("%lld áreas · %lld páginas nuevas", count, count)
        }
        if destination == .separateDocuments {
            return count == 1
                ? L10n.t("1 área · 1 documento")
                : L10n.t("%lld áreas · %lld documentos", count, count)
        }
        return count == 1
            ? L10n.t("1 área · 1 documento de 1 página")
            : L10n.t("%lld áreas · 1 documento de %lld páginas", count, count)
    }

    var confirmButtonTitle: String {
        let count = regions.count
        if case .existingDocument = target {
            return count == 1 ? L10n.t("Añadir 1 página") : L10n.t("Añadir %lld páginas", count)
        }
        if destination == .separateDocuments {
            return count == 1 ? L10n.t("Crear 1 documento") : L10n.t("Crear %lld documentos", count)
        }
        return L10n.t("Crear documento")
    }

    var canConfirm: Bool {
        guard phase == .ready, !regions.isEmpty, !isApplying else { return false }
        if case .existingDocument(let session) = target {
            return session.canAddPages
        }
        return supportsSingleDocument || destination == .separateDocuments
    }

    var fallbackHint: String? {
        guard phase == .ready, !detectionFoundMultiple, regions.count <= 1 else { return nil }
        return L10n.t("No se han detectado varias áreas. Puedes dividir el escaneo a mano.")
    }

    var hasMultipleDocumentHint: Bool {
        detectionFoundMultiple
    }

    // MARK: - Selección y edición

    var selectedRegion: SplitRegion? {
        guard let id = selectedRegionID else { return nil }
        return regions.first { $0.id == id }
    }

    var selectedRegionIndex: Int? {
        guard let id = selectedRegionID else { return nil }
        return regions.firstIndex { $0.id == id }
    }

    func select(_ id: UUID?) {
        selectedRegionID = id
    }

    func addRegion(_ rect: CGRect) {
        let normalized = clamp(rect)
        guard normalized.width >= 0.02, normalized.height >= 0.02 else { return }
        pushUndo()
        let region = SplitRegion(rect: normalized)
        regions.append(region)
        selectedRegionID = region.id
        didEdit = true
        imageCache.removeAllObjects()
        normalizeDestination()
    }

    func deleteSelected() {
        guard let id = selectedRegionID,
              let index = regions.firstIndex(where: { $0.id == id }) else { return }
        deleteRegion(id: id, index: index)
    }

    func deleteRegion(id: UUID) {
        guard let index = regions.firstIndex(where: { $0.id == id }) else { return }
        deleteRegion(id: id, index: index)
    }

    private func deleteRegion(id: UUID, index: Int) {
        pushUndo()
        regions.remove(at: index)
        if regions.isEmpty {
            selectedRegionID = nil
        } else {
            selectedRegionID = regions[min(index, regions.count - 1)].id
        }
        didEdit = true
        imageCache.removeAllObjects()
        normalizeDestination()
    }

    func rotateSelected(by degrees: Int) {
        guard let id = selectedRegionID else { return }
        rotateRegion(id: id, by: degrees)
    }

    func rotateRegion(id: UUID, by degrees: Int) {
        guard let index = regions.firstIndex(where: { $0.id == id }) else { return }
        pushUndo()
        regions[index].rotation = normalizedDegrees(regions[index].rotation + degrees)
        didEdit = true
        imageCache.removeAllObjects()
    }

    func rotateAll(by degrees: Int) {
        guard !regions.isEmpty else { return }
        pushUndo()
        for index in regions.indices {
            regions[index].rotation = normalizedDegrees(regions[index].rotation + degrees)
        }
        didEdit = true
        imageCache.removeAllObjects()
    }

    func splitSelected(axis: SplitAxis) {
        guard let id = selectedRegionID,
              let index = regions.firstIndex(where: { $0.id == id }) else { return }
        let region = regions[index]
        let cut = analysis?.bestSplit(in: region.rect, axis: axis)
            ?? (axis == .vertical ? region.rect.midX : region.rect.midY)
        let first: CGRect
        let second: CGRect
        if axis == .vertical {
            guard cut - region.rect.minX >= 0.02,
                  region.rect.maxX - cut >= 0.02 else { return }
            first = CGRect(
                x: region.rect.minX,
                y: region.rect.minY,
                width: cut - region.rect.minX,
                height: region.rect.height
            )
            second = CGRect(
                x: cut,
                y: region.rect.minY,
                width: region.rect.maxX - cut,
                height: region.rect.height
            )
        } else {
            guard cut - region.rect.minY >= 0.02,
                  region.rect.maxY - cut >= 0.02 else { return }
            first = CGRect(
                x: region.rect.minX,
                y: region.rect.minY,
                width: region.rect.width,
                height: cut - region.rect.minY
            )
            second = CGRect(
                x: region.rect.minX,
                y: cut,
                width: region.rect.width,
                height: region.rect.maxY - cut
            )
        }

        pushUndo()
        let firstRegion = SplitRegion(rect: clamp(first), rotation: region.rotation)
        let secondRegion = SplitRegion(rect: clamp(second), rotation: region.rotation)
        regions.remove(at: index)
        regions.insert(contentsOf: [firstRegion, secondRegion], at: index)
        selectedRegionID = firstRegion.id
        didEdit = true
        imageCache.removeAllObjects()
        normalizeDestination()
    }

    func splitAllInFour() {
        guard let id = selectedRegionID,
              let index = regions.firstIndex(where: { $0.id == id }) else { return }
        let region = regions[index]
        let vertical = analysis?.bestSplit(in: region.rect, axis: .vertical)
            ?? region.rect.midX
        guard vertical - region.rect.minX >= 0.02,
              region.rect.maxX - vertical >= 0.02 else { return }

        let left = CGRect(
            x: region.rect.minX,
            y: region.rect.minY,
            width: vertical - region.rect.minX,
            height: region.rect.height
        )
        let right = CGRect(
            x: vertical,
            y: region.rect.minY,
            width: region.rect.maxX - vertical,
            height: region.rect.height
        )
        let leftCut = analysis?.bestSplit(in: left, axis: .horizontal) ?? left.midY
        let rightCut = analysis?.bestSplit(in: right, axis: .horizontal) ?? right.midY
        guard leftCut - left.minY >= 0.02, left.maxY - leftCut >= 0.02,
              rightCut - right.minY >= 0.02, right.maxY - rightCut >= 0.02 else { return }

        let quadrants = [
            // Orden de lectura: izquierda-arriba, derecha-arriba,
            // izquierda-abajo, derecha-abajo.
            CGRect(x: left.minX, y: left.minY, width: left.width, height: leftCut - left.minY),
            CGRect(x: right.minX, y: right.minY, width: right.width, height: rightCut - right.minY),
            CGRect(x: left.minX, y: leftCut, width: left.width, height: left.maxY - leftCut),
            CGRect(x: right.minX, y: rightCut, width: right.width, height: right.maxY - rightCut)
        ].map { SplitRegion(rect: clamp($0), rotation: region.rotation) }

        pushUndo()
        regions.remove(at: index)
        regions.insert(contentsOf: quadrants, at: index)
        selectedRegionID = quadrants.first?.id
        didEdit = true
        imageCache.removeAllObjects()
        normalizeDestination()
    }

    func tightenSelected() {
        guard let id = selectedRegionID,
              let index = regions.firstIndex(where: { $0.id == id }),
              let analysis else { return }
        pushUndo()
        regions[index].rect = clamp(analysis.tightened(regions[index].rect))
        didEdit = true
        imageCache.removeAllObjects()
    }

    func mergeAllIntoOne() {
        guard regions.count > 1 else { return }
        let union = regions.dropFirst().reduce(regions[0].rect) { $0.union($1.rect) }
        pushUndo()
        let region = SplitRegion(rect: clamp(union))
        regions = [region]
        selectedRegionID = region.id
        didEdit = true
        imageCache.removeAllObjects()
        normalizeDestination()
    }

    func sortByPosition() {
        guard regions.count > 1 else { return }
        pushUndo()
        let order = ScanSplitAnalysis.readingOrder(regions.map(\.rect))
        var remaining = regions
        var sorted: [SplitRegion] = []
        for rect in order {
            if let index = remaining.firstIndex(where: { $0.rect == rect }) {
                sorted.append(remaining.remove(at: index))
            }
        }
        sorted.append(contentsOf: remaining)
        regions = sorted
        didEdit = true
        imageCache.removeAllObjects()
    }

    func moveRegion(from source: Int, to destination: Int) {
        guard regions.indices.contains(source) else { return }
        let target = max(0, min(destination, regions.count - 1))
        guard source != target else { return }
        pushUndo()
        let region = regions.remove(at: source)
        regions.insert(region, at: target)
        selectedRegionID = region.id
        didEdit = true
        imageCache.removeAllObjects()
    }

    // MARK: - Edición interactiva

    private func snapshot() -> Snapshot {
        Snapshot(regions: regions, selected: selectedRegionID)
    }

    private func pushUndo() {
        undoStack.append(snapshot())
        if undoStack.count > undoLimit {
            undoStack.removeFirst(undoStack.count - undoLimit)
        }
        redoStack.removeAll()
        refreshUndoState()
    }

    func beginInteractiveEdit() {
        guard interactiveSnapshot == nil else { return }
        interactiveSnapshot = snapshot()
    }

    func updateRegionRect(_ id: UUID, rect: CGRect) {
        guard let index = regions.firstIndex(where: { $0.id == id }) else { return }
        let clamped = clamp(rect)
        guard clamped.width >= 0.015, clamped.height >= 0.015 else { return }
        regions[index].rect = clamped
    }

    func endInteractiveEdit() {
        guard let snapshot = interactiveSnapshot else { return }
        interactiveSnapshot = nil
        undoStack.append(snapshot)
        if undoStack.count > undoLimit {
            undoStack.removeFirst(undoStack.count - undoLimit)
        }
        redoStack.removeAll()
        refreshUndoState()
        didEdit = true
        normalizeDestination()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot())
        regions = previous.regions
        selectedRegionID = previous.selected
        imageCache.removeAllObjects()
        refreshUndoState()
        didEdit = true
        normalizeDestination()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot())
        regions = next.regions
        selectedRegionID = next.selected
        imageCache.removeAllObjects()
        refreshUndoState()
        didEdit = true
        normalizeDestination()
    }

    private func refreshUndoState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    // MARK: - Imágenes y medidas

    func regionImage(_ region: SplitRegion, maxWidth: CGFloat = 320) -> NSImage? {
        let key = "\(region.id.uuidString)-\(region.rect.origin.x)-\(region.rect.origin.y)-\(region.rect.width)-\(region.rect.height)-\(region.rotation)-\(Int(maxWidth))"
        if let cached = imageCache.object(forKey: key as NSString) { return cached }
        guard let preview = previewCGImage,
              let cropped = PDFService.crop(preview, normalizedRect: region.rect) else {
            return nil
        }
        let rotated = region.rotation == 0
            ? cropped
            : (PDFService.rotate(cropped, degrees: region.rotation) ?? cropped)
        let result = PDFService.scaled(
            rotated,
            maxPixelWidth: max(120, Int(maxWidth * 2))
        ) ?? rotated
        let image = NSImage(cgImage: result, size: NSSize(width: result.width, height: result.height))
        imageCache.setObject(image, forKey: key as NSString)
        return image
    }

    func dimensions(for region: SplitRegion) -> CGSize {
        guard sourcePixelSize.width > 0, profile.dpi > 0 else { return .zero }
        var width = region.rect.width * sourcePixelSize.width / CGFloat(profile.dpi) * 25.4
        var height = region.rect.height * sourcePixelSize.height / CGFloat(profile.dpi) * 25.4
        if normalizedDegrees(region.rotation) % 180 != 0 {
            swap(&width, &height)
        }
        return CGSize(width: width, height: height)
    }

    func dimensionsText(for region: SplitRegion) -> String {
        let size = dimensions(for: region)
        return L10n.t("%lld × %lld mm", Int(round(size.width)), Int(round(size.height)))
    }

    func contentBounds() -> CGRect {
        analysis?.contentBounds() ?? CGRect(x: 0.02, y: 0.02, width: 0.96, height: 0.96)
    }

    // MARK: - Utilidades

    private func normalizeDestination() {
        if case .existingDocument = target {
            destination = .singleDocument
            return
        }
        if !supportsSingleDocument, destination == .singleDocument {
            destination = .separateDocuments
        }
    }

    private func clamp(_ rect: CGRect) -> CGRect {
        let x = min(max(rect.minX, 0), 1)
        let y = min(max(rect.minY, 0), 1)
        let maxX = min(max(rect.maxX, x), 1)
        let maxY = min(max(rect.maxY, y), 1)
        return CGRect(x: x, y: y, width: maxX - x, height: maxY - y)
    }

    private func normalizedDegrees(_ degrees: Int) -> Int {
        ((degrees % 360) + 360) % 360
    }
}
