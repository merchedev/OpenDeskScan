import Foundation
import AppKit
import Combine

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var session: DocumentSession?
    @Published var profiles: [ScanProfile] = []
    @Published var drafts: [DraftSummary] = []
    @Published var selectedProfileID: UUID?
    @Published var paperSize: PaperSize = .automatic
    @Published var activeSheet: ActiveSheet?
    @Published var savedResult: SavedResult?
    @Published var startupError: String?
    @Published var isBusy = false
    @Published var busyMessage = ""
    @Published var scanFolderPath = ""
    @Published var activeSplit: SplitScanModel?

    private let profileStore = ProfileStore()
    private let draftStore = DraftStore()
    private let defaults = UserDefaults.standard
    private var splitObserver: AnyCancellable?

    init() {
        migrateLegacyDefaultsIfNeeded()
        ScannerService.cleanupTemporaryLogs()
        SplitScanModel.cleanupTemporaryDirectories()
        do {
            try AppPaths.ensureDirectories()
            scanFolderPath = AppPaths.scans.path
            profiles = try profileStore.load()
            if selectedProfileID == nil { selectedProfileID = profiles.first?.id }
        } catch {
            startupError = error.localizedDescription
        }
        reloadDrafts()

        #if ESCANEAR_TESTING
        if ProcessInfo.processInfo.environment["ESCANEAR_AUTOSTART_SPLIT"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if self.profiles.isEmpty {
                    let profile = ScanProfile(name: "Test", format: .pdf)
                    self.profiles = [profile]
                    self.selectedProfileID = profile.id
                }
                self.requestSplitScan()
            }
        }
        #endif
    }

    /// Recupera los ajustes de la versión anterior (bundle ID antiguo).
    private func migrateLegacyDefaultsIfNeeded() {
        guard let legacy = UserDefaults(suiteName: "com.merchedev.escanearhpf4580") else { return }
        for key in ["paperSize", "lastPrinterIP", "scannerConnection", "scannerIPAddress"] {
            if defaults.object(forKey: key) == nil, let value = legacy.object(forKey: key) {
                defaults.set(value, forKey: key)
            }
        }
    }

    // MARK: - Perfiles

    func reloadProfiles() {
        do {
            profiles = try profileStore.load()
            if selectedProfileID == nil || !profiles.contains(where: { $0.id == selectedProfileID }) {
                selectedProfileID = profiles.first?.id
            }
        } catch {
            showError(error)
        }
    }

    func saveProfile(_ profile: ScanProfile, isNew: Bool) {
        if isNew {
            profiles.append(profile)
        } else if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        do {
            try profileStore.save(profiles)
            selectedProfileID = profile.id
        } catch {
            showError(error)
        }
    }

    func deleteProfile(_ profile: ScanProfile) {
        guard confirm(
            title: L10n.t("Eliminar perfil"),
            message: L10n.t("¿Eliminar el perfil “%@”?", profile.name),
            confirmTitle: L10n.t("Eliminar")
        ) else { return }

        profiles.removeAll { $0.id == profile.id }
        do {
            try profileStore.save(profiles)
            if selectedProfileID == profile.id {
                selectedProfileID = profiles.first?.id
            }
        } catch {
            showError(error)
        }
    }

    func validateProfileName(_ name: String, excluding id: UUID?) -> String? {
        profileStore.validate(name: name, profiles: profiles, excluding: id)
    }

    var selectedProfile: ScanProfile? {
        guard let id = selectedProfileID else { return nil }
        return profiles.first { $0.id == id }
    }

    // MARK: - Inicio de documento

    func requestScan(profile: ScanProfile) {
        if session != nil {
            requestNewDocument()
            return
        }
        startDocument(profile: profile, paper: .automatic, scanImmediately: true)
    }

    func requestStartScanWithOptions(profile: ScanProfile) {
        if session != nil {
            requestNewDocument()
            return
        }
        activeSheet = .scanStart(profile)
    }

    func startDocument(profile: ScanProfile, paper: PaperSize, scanImmediately: Bool = true) {
        do {
            let session = try DocumentSession.create(profile: profile)
            self.session = session
            self.paperSize = paper
            defaults.set(paper.rawValue, forKey: "paperSize")
            if scanImmediately {
                scanNewPage()
            }
        } catch {
            showError(error)
        }
    }

    func requestNewDocument() {
        guard let session = session else { return }
        if session.pageCount == 0 {
            try? session.discardDraft()
            self.session = nil
            reloadDrafts()
            return
        }

        let alert = NSAlert()
        alert.messageText = L10n.t("Hay un documento sin guardar")
        alert.informativeText = L10n.t("Puedes guardarlo, descartarlo o seguir editándolo.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.t("Guardar"))
        alert.addButton(withTitle: L10n.t("Descartar"))
        alert.addButton(withTitle: L10n.t("Cancelar"))
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            Task { await saveAndClose(askConfirmation: false) }
        } else if response == .alertSecondButtonReturn {
            if confirm(title: L10n.t("Descartar documento"), message: L10n.t("Se perderán las páginas no guardadas."), confirmTitle: L10n.t("Descartar")) {
                try? session.discardDraft()
                self.session = nil
                reloadDrafts()
            }
        }
    }

    func closeDocument() {
        requestNewDocument()
    }

    func prepareForTermination() -> Bool {
        guard let session = session, session.pageCount > 0 else {
            if let session = session { try? session.discardDraft() }
            return true
        }
        session.autosave()
        let alert = NSAlert()
        alert.messageText = L10n.t("El documento se conservará como borrador")
        alert.informativeText = L10n.t("Si cierras ahora, podrás recuperarlo la próxima vez que abras la app. También puedes cancelar y guardarlo como PDF.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.t("Cerrar y conservar borrador"))
        alert.addButton(withTitle: L10n.t("Cancelar"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: - Escanear

    func requestScanPage(insertAfter: UUID? = nil) {
        guard let session = session, !session.isScanning else { return }
        guard session.canAddPages else {
            showError(AppError.message(L10n.t("Los documentos PNG solo pueden tener una imagen. Guarda esta y crea otro documento.")))
            return
        }
        performScan(paper: .automatic, insertAfter: insertAfter)
    }

    func requestScanPageWithOptions(insertAfter: UUID? = nil) {
        guard let session = session, !session.isScanning else { return }
        guard session.canAddPages else {
            showError(AppError.message(L10n.t("Los documentos PNG solo pueden tener una imagen. Guarda esta y crea otro documento.")))
            return
        }
        activeSheet = .scan(insertAfter: insertAfter)
    }

    func requestSplitScan() {
        guard activeSheet == nil, activeSplit == nil else { return }

        let profile: ScanProfile
        let target: SplitScanTarget
        if let current = session {
            if current.pageCount == 0 {
                // Un documento vacío no debe impedir crear documentos
                // separados desde la revisión.
                profile = current.profile
                target = .newDocument
                try? current.discardDraft()
                self.session = nil
                reloadDrafts()
            } else {
                guard !current.isScanning else { return }
                guard current.canAddPages else {
                    showError(AppError.message(L10n.t("Los documentos PNG solo pueden tener una imagen. Guarda esta y crea otro documento.")))
                    return
                }
                guard current.profile.format != .png else {
                    showError(AppError.message(L10n.t("El perfil PNG guarda una imagen por documento y no admite varias páginas. Empieza un documento nuevo desde la pantalla de inicio para dividir varios PNG.")))
                    return
                }
                profile = current.profile
                target = .existingDocument(current)
            }
        } else {
            guard let selected = selectedProfile else {
                showError(AppError.message(L10n.t("Crea un perfil de escaneo antes de empezar.")))
                return
            }
            profile = selected
            target = .newDocument
        }

        let split = SplitScanModel(profile: profile, target: target)
        activeSplit = split
        observeSplit(split)
        activeSheet = .splitScan
    }

    private func observeSplit(_ split: SplitScanModel?) {
        splitObserver = split?.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    func cancelSplitScan() {
        activeSplit?.cleanup()
        activeSplit = nil
        observeSplit(nil)
        activeSheet = nil
    }

    func confirmSplitScan() async {
        guard let split = activeSplit, split.canConfirm else { return }
        split.isApplying = true
        split.applyProgress = L10n.t("Preparando las páginas…")
        defer {
            split.isApplying = false
            split.applyProgress = nil
        }

        let regions = split.regions.map { (rect: $0.rect, rotation: $0.rotation) }
        do {
            switch split.target {
            case .existingDocument(let session):
                guard let relative = split.sourceRelative else {
                    throw AppError.message(L10n.t("No se encontró el escaneo de la división."))
                }
                let scanner = ScannerService(draftStore: draftStore)
                let pages = try scanner.materializePages(
                    documentID: session.document.id,
                    profile: split.profile,
                    sourceRelative: relative,
                    regions: regions
                ) { [weak split] message in
                    split?.applyProgress = message
                }
                let groupID = session.isBatch ? session.selectedPage?.groupID : nil
                session.addScannedPages(pages, groupID: groupID)
                activeSplit = nil
                observeSplit(nil)
                activeSheet = nil

            case .newDocument:
                try createDocumentFromSplit(split, regions: regions)
                split.cleanup()
                activeSplit = nil
                observeSplit(nil)
                activeSheet = nil
                #if ESCANEAR_TESTING
                if ProcessInfo.processInfo.environment["ESCANEAR_AUTOSAVE_SPLIT"] == "1" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        self.requestSave()
                    }
                }
                #endif
            }
        } catch {
            showError(error)
        }
    }

    private func createDocumentFromSplit(
        _ split: SplitScanModel,
        regions: [(rect: CGRect, rotation: Int)]
    ) throws {
        split.applyProgress = L10n.t("Creando el documento…")
        let groups: [ScanGroup]? = split.destination == .separateDocuments
            ? regions.indices.map { ScanGroup(title: L10n.t("Documento %lld", $0 + 1)) }
            : nil
        let document = ScanDocument(profile: split.profile, groups: groups)
        let directory = try draftStore.createDraft(document)

        do {
            let copyDirectory = directory.appendingPathComponent("split/\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: copyDirectory, withIntermediateDirectories: true)
            let targetSource = copyDirectory.appendingPathComponent("source.png")
            try FileManager.default.copyItem(at: split.sourceURL, to: targetSource)
            let relative = draftStore.relativePath(from: targetSource, documentID: document.id)

            let session = DocumentSession(
                document: document,
                directory: directory,
                draftStore: draftStore
            )
            let scanner = ScannerService(draftStore: draftStore)
            var pages = try scanner.materializePages(
                documentID: document.id,
                profile: split.profile,
                sourceRelative: relative,
                regions: regions
            ) { [weak split] message in
                split?.applyProgress = message
            }
            if let groups {
                for index in pages.indices {
                    pages[index].groupID = groups[min(index, groups.count - 1)].id
                }
            }
            session.addScannedPages(pages)
            self.session = session
        } catch {
            try? draftStore.deleteDirectory(directory)
            throw error
        }
    }

    // MARK: - Deshacer global

    var canUndo: Bool {
        if let activeSplit { return activeSplit.canUndo }
        return session?.canUndo ?? false
    }

    var canRedo: Bool {
        if let activeSplit { return activeSplit.canRedo }
        return session?.canRedo ?? false
    }

    func performScan(paper: PaperSize, insertAfter: UUID?) {
        guard let session = session else { return }
        activeSheet = nil
        paperSize = paper
        Task {
            do {
                try await session.addScannedPage(paper: paper, insertAfter: insertAfter)
                if paper == .free, let pageID = session.selectedPageID {
                    activeSheet = .crop(pageID)
                }
            } catch {
                showError(error)
            }
        }
    }

    func performStartScan(profile: ScanProfile, paper: PaperSize) {
        activeSheet = nil
        startDocument(profile: profile, paper: paper, scanImmediately: true)
    }

    /// Escaneo inmediato con el tamaño actual. Se usa al iniciar un documento.
    /// Los escaneos normales llaman a `performScan` con Automático.
    func scanNewPage(insertAfter: UUID? = nil) {
        guard let session = session, !session.isScanning else { return }
        guard session.canAddPages else {
            showError(AppError.message(L10n.t("Los documentos PNG solo pueden tener una imagen. Guarda esta y crea otro documento.")))
            return
        }
        Task {
            do {
                try await session.addScannedPage(paper: paperSize, insertAfter: insertAfter)
                if paperSize == .free, let pageID = session.selectedPageID {
                    activeSheet = .crop(pageID)
                }
            } catch {
                showError(error)
            }
        }
    }

    func replacePage(_ pageID: UUID) {
        activeSheet = .replace(pageID)
    }

    func performReplace(pageID: UUID, paper: PaperSize) {
        guard let session = session else { return }
        activeSheet = nil
        Task {
            do {
                try await session.replacePage(pageID, paper: paper)
                self.paperSize = paper
                defaults.set(paper.rawValue, forKey: "paperSize")
                if paper == .free, let pageID = session.selectedPageID {
                    activeSheet = .crop(pageID)
                }
            } catch {
                showError(error)
            }
        }
    }

    func deleteSelectedPage() {
        guard let session = session, let page = session.selectedPage else { return }
        let number = (session.selectedPageIndex ?? 0) + 1
        guard confirm(
            title: L10n.t("Eliminar página"),
            message: L10n.t("¿Eliminar la página %lld? Podrás deshacerlo mientras el documento esté abierto.", number),
            confirmTitle: L10n.t("Eliminar")
        ) else { return }
        session.deletePage(page.id)
    }

    func deletePage(_ pageID: UUID) {
        guard let session = session,
              let index = session.pages.firstIndex(where: { $0.id == pageID }) else { return }
        guard confirm(
            title: L10n.t("Eliminar página"),
            message: L10n.t("¿Eliminar la página %lld? Podrás deshacerlo mientras el documento esté abierto.", index + 1),
            confirmTitle: L10n.t("Eliminar")
        ) else { return }
        session.deletePage(pageID)
    }

    // MARK: - Editar páginas

    func rotateSelected(degrees: Int) {
        guard let session = session else { return }
        Task {
            do {
                try await session.rotateSelected(degrees: degrees)
            } catch {
                showError(error)
            }
        }
    }

    func resetSelectedPage() {
        guard let session = session, let page = session.selectedPage, page.isEdited else { return }
        do {
            try session.resetPage(page.id)
        } catch {
            showError(error)
        }
    }

    func applyCrop(pageID: UUID, normalizedRect: CGRect) {
        guard let session = session else { return }
        activeSheet = nil
        Task {
            do {
                try await session.applyCrop(pageID: pageID, normalizedRect: normalizedRect)
            } catch {
                showError(error)
            }
        }
    }

    func changePaperSize(pageID: UUID, paper: PaperSize) {
        guard let session = session, !session.isScanning else { return }
        if paper == .free {
            activeSheet = .crop(pageID)
            return
        }
        Task {
            do {
                try await session.changePaperSize(pageID: pageID, paper: paper)
            } catch {
                showError(error)
            }
        }
    }

    func undo() {
        if let activeSplit {
            activeSplit.undo()
        } else {
            session?.undo()
        }
    }

    func redo() {
        if let activeSplit {
            activeSplit.redo()
        } else {
            session?.redo()
        }
    }

    func movePage(_ pageID: UUID, to index: Int) {
        session?.movePage(pageID, to: index)
    }

    func moveSelected(by offset: Int) {
        session?.moveSelected(by: offset)
    }

    // MARK: - Guardar

    func requestSave() {
        guard let session = session, session.pageCount > 0 else { return }
        activeSheet = .saveSummary
    }

    func performSave() async {
        guard let session = session else { return }
        isBusy = true
        busyMessage = session.isBatch
            ? L10n.t("Guardando los documentos…")
            : L10n.t("Guardando el documento…")
        defer {
            isBusy = false
            busyMessage = ""
        }
        do {
            if session.isBatch {
                let urls = try await session.saveAll { [weak self] message in
                    self?.busyMessage = message
                }
                guard let first = urls.first else { return }
                savedResult = SavedResult(url: first)
                self.session = nil
                reloadDrafts()
                activeSheet = .savedBatch(urls)
            } else {
                let url = try await session.save { [weak self] message in
                    self?.busyMessage = message
                }
                self.session = nil
                reloadDrafts()
                activeSheet = .saved(url)
            }
        } catch {
            showError(error)
        }
    }

    func saveAndClose(askConfirmation: Bool = true) async {
        guard let session = session else { return }
        if session.pageCount == 0 {
            try? session.discardDraft()
            self.session = nil
            reloadDrafts()
            return
        }
        if askConfirmation {
            let message = session.isBatch
                ? L10n.t("Se guardarán los documentos en %@ y se cerrará el lote.", AppPaths.scans.path)
                : L10n.t("Se guardará el PDF en %@ y se cerrará el documento.", AppPaths.scans.path)
            guard confirm(
                title: session.isBatch ? L10n.t("Guardar lote") : L10n.t("Guardar documento"),
                message: message,
                confirmTitle: L10n.t("Guardar")
            ) else { return }
        }
        isBusy = true
        busyMessage = session.isBatch
            ? L10n.t("Guardando los documentos…")
            : L10n.t("Guardando el documento…")
        defer {
            isBusy = false
            busyMessage = ""
        }
        do {
            if session.isBatch {
                let urls = try await session.saveAll { [weak self] message in
                    self?.busyMessage = message
                }
                guard let first = urls.first else { return }
                self.session = nil
                reloadDrafts()
                savedResult = SavedResult(url: first)
                activeSheet = .savedBatch(urls)
            } else {
                let url = try await session.save { [weak self] message in
                    self?.busyMessage = message
                }
                self.session = nil
                reloadDrafts()
                savedResult = SavedResult(url: url)
                activeSheet = .saved(url)
            }
        } catch {
            showError(error)
        }
    }

    func requestFinalPreview() {
        guard let session = session else { return }
        if session.isBatch {
            showError(AppError.message(L10n.t("En un lote cada documento se guarda por separado. Usa Guardar todo.")))
            return
        }
        isBusy = true
        busyMessage = L10n.t("Preparando la vista previa…")
        defer {
            isBusy = false
            busyMessage = ""
        }
        do {
            let url = try session.finalPreview()
            activeSheet = .finalPreview(url)
        } catch {
            showError(error)
        }
    }

    // MARK: - Borradores

    func reloadDrafts() {
        drafts = draftStore.summaries()
    }

    func recoverDraft(_ draft: DraftSummary) {
        if session != nil {
            requestNewDocument()
            return
        }
        do {
            let session = try DocumentSession.recover(summary: draft)
            self.session = session
        } catch {
            showError(error)
        }
    }

    func discardDraft(_ draft: DraftSummary) {
        let message = draft.documentCount > 1
            ? L10n.t("¿Descartar el lote de %lld documentos y %lld páginas? Esta acción no se puede deshacer.", draft.documentCount, draft.pageCount)
            : L10n.t("¿Descartar el borrador de %lld páginas? Esta acción no se puede deshacer.", draft.pageCount)
        guard confirm(
            title: L10n.t("Descartar borrador"),
            message: message,
            confirmTitle: L10n.t("Descartar")
        ) else { return }
        do {
            try draftStore.delete(draft)
            reloadDrafts()
        } catch {
            showError(error)
        }
    }

    // MARK: - Utilidades

    func setPaperSize(_ paper: PaperSize) {
        paperSize = paper
        defaults.set(paper.rawValue, forKey: "paperSize")
    }

    func openPrinterSetup() {
        guard activeSplit == nil else { return }
        activeSheet = .printerSetup
    }

    func openPrintSetup() {
        guard activeSplit == nil else { return }
        activeSheet = .printSetup
    }

    func openScannerSetup() {
        guard activeSplit == nil else { return }
        activeSheet = .scannerSetup
    }

    func openScansFolder() {
        AppPaths.openScansFolder()
    }

    func chooseScanFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: scanFolderPath, isDirectory: true)
        panel.message = L10n.t("Elige la carpeta donde se guardarán los escaneos.")
        panel.prompt = L10n.t("Usar esta carpeta")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            AppPaths.setScanFolder(url)
            scanFolderPath = url.path
        } catch {
            showError(error)
        }
    }

    /// Oferta única para recuperar la carpeta de escaneos de versiones anteriores.
    func offerLegacyScanFolderIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "didOfferLegacyScanFolder") else { return }
        guard AppPaths.isUsingDefaultScanFolder else { return }

        let fm = FileManager.default
        let legacy = AppPaths.legacyScans
        guard fm.fileExists(atPath: legacy.path) else { return }
        let newContents = (try? fm.contentsOfDirectory(atPath: AppPaths.scans.path)) ?? []
        guard newContents.isEmpty else { return }

        defaults.set(true, forKey: "didOfferLegacyScanFolder")

        let alert = NSAlert()
        alert.messageText = L10n.t("Tus escaneos anteriores están en ~/Pictures/Escaneos")
        alert.informativeText = L10n.t("OpenDeskScan guardará los nuevos escaneos en ~/Pictures/OpenDeskScan. Puedes seguir usando la carpeta anterior o copiar los archivos a la nueva.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L10n.t("Usar OpenDeskScan"))
        alert.addButton(withTitle: L10n.t("Usar Escaneos"))
        alert.addButton(withTitle: L10n.t("Copiar a OpenDeskScan"))

        switch alert.runModal() {
        case .alertSecondButtonReturn:
            AppPaths.setScanFolder(legacy)
            scanFolderPath = legacy.path
        case .alertThirdButtonReturn:
            do {
                try fm.createDirectory(at: AppPaths.scans, withIntermediateDirectories: true)
                let files = (try? fm.contentsOfDirectory(
                    at: legacy,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                )) ?? []
                for file in files {
                    guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                    let destination = AppPaths.scans.appendingPathComponent(file.lastPathComponent)
                    if !fm.fileExists(atPath: destination.path) {
                        try? fm.copyItem(at: file, to: destination)
                    }
                }
                scanFolderPath = AppPaths.scans.path
            } catch {
                showError(error)
            }
        default:
            scanFolderPath = AppPaths.scans.path
        }
    }

    func showInFinder(_ url: URL) {
        AppPaths.revealInFinder(url)
    }

    func showInFinder(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = L10n.t("No se pudo completar la operación")
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.t("Aceptar"))
        alert.runModal()
    }

    func confirm(title: String, message: String, confirmTitle: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: confirmTitle)
        alert.addButton(withTitle: L10n.t("Cancelar"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}

struct SavedResult: Identifiable {
    var id: String { url.path }
    var url: URL
}

enum ActiveSheet: Identifiable {
    case profileEditor(ProfileEditorContext)
    case scan(insertAfter: UUID?)
    case scanStart(ScanProfile)
    case printerSetup
    case printSetup
    case scannerSetup
    case crop(UUID)
    case replace(UUID)
    case saveSummary
    case finalPreview(URL)
    case saved(URL)
    case savedBatch([URL])
    case splitScan

    var id: String {
        switch self {
        case .profileEditor(let context): return "profile-\(context.id.uuidString)"
        case .scan(let insertAfter): return "scan-\(insertAfter?.uuidString ?? "end")"
        case .scanStart(let profile): return "scan-start-\(profile.id.uuidString)"
        case .printerSetup: return "printer-setup"
        case .printSetup: return "print-setup"
        case .scannerSetup: return "scanner-setup"
        case .crop(let id): return "crop-\(id.uuidString)"
        case .replace(let id): return "replace-\(id.uuidString)"
        case .saveSummary: return "save"
        case .finalPreview(let url): return "preview-\(url.path)"
        case .saved(let url): return "saved-\(url.path)"
        case .savedBatch(let urls): return "saved-batch-\(urls.map(\.path).joined(separator: "|"))"
        case .splitScan: return "split-scan"
        }
    }
}

struct ProfileEditorContext: Identifiable {
    var id = UUID()
    var profile: ScanProfile?
    var isManual: Bool
    var startImmediately: Bool

    static var newProfile: ProfileEditorContext {
        ProfileEditorContext(profile: nil, isManual: false, startImmediately: false)
    }

    static func edit(_ profile: ScanProfile) -> ProfileEditorContext {
        ProfileEditorContext(profile: profile, isManual: false, startImmediately: false)
    }

    static var manual: ProfileEditorContext {
        ProfileEditorContext(profile: ScanProfile.manual, isManual: true, startImmediately: true)
    }
}
