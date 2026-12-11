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

    private let profileStore = ProfileStore()
    private let draftStore = DraftStore()
    private let defaults = UserDefaults.standard

    init() {
        migrateLegacyDefaultsIfNeeded()
        ScannerService.cleanupTemporaryLogs()
        do {
            try AppPaths.ensureDirectories()
            scanFolderPath = AppPaths.scans.path
            profiles = try profileStore.load()
            if selectedProfileID == nil { selectedProfileID = profiles.first?.id }
        } catch {
            startupError = error.localizedDescription
        }
        reloadDrafts()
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
        session?.undo()
    }

    func redo() {
        session?.redo()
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
        busyMessage = L10n.t("Guardando el documento…")
        defer {
            isBusy = false
            busyMessage = ""
        }
        do {
            let url = try await session.save { [weak self] message in
                self?.busyMessage = message
            }
            self.session = nil
            reloadDrafts()
            activeSheet = .saved(url)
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
            guard confirm(
                title: L10n.t("Guardar documento"),
                message: L10n.t("Se guardará el PDF en %@ y se cerrará el documento.", AppPaths.scans.path),
                confirmTitle: L10n.t("Guardar")
            ) else { return }
        }
        isBusy = true
        busyMessage = L10n.t("Guardando el documento…")
        defer {
            isBusy = false
            busyMessage = ""
        }
        do {
            let url = try await session.save { [weak self] message in
                self?.busyMessage = message
            }
            self.session = nil
            reloadDrafts()
            savedResult = SavedResult(url: url)
            activeSheet = .saved(url)
        } catch {
            showError(error)
        }
    }

    func requestFinalPreview() {
        guard let session = session else { return }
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
        guard confirm(
            title: L10n.t("Descartar borrador"),
            message: L10n.t("¿Descartar el borrador de %lld páginas? Esta acción no se puede deshacer.", draft.pageCount),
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
        activeSheet = .printerSetup
    }

    func openPrintSetup() {
        activeSheet = .printSetup
    }

    func openScannerSetup() {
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
