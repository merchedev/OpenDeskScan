import Foundation

final class DraftStore {
    private let fm = FileManager.default
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    func createDraft(_ document: ScanDocument) throws -> URL {
        try AppPaths.ensureDirectories()
        let directory = AppPaths.draftDirectory(for: document.id)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try fm.createDirectory(at: directory.appendingPathComponent("pages", isDirectory: true), withIntermediateDirectories: true)
        try save(document, in: directory)
        return directory
    }

    func save(_ document: ScanDocument, in directory: URL) throws {
        var updated = document
        updated.modifiedAt = Date()
        let data = try encoder.encode(updated)
        let manifest = directory.appendingPathComponent("manifest.json")
        try data.write(to: manifest, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: manifest.path)
    }

    func load(from directory: URL) throws -> ScanDocument {
        guard let directoryID = UUID(uuidString: directory.lastPathComponent) else {
            throw AppError.message(L10n.t("El borrador no tiene un identificador válido."))
        }
        let data = try Data(contentsOf: directory.appendingPathComponent("manifest.json"))
        let document = try decoder.decode(ScanDocument.self, from: data)
        guard document.id == directoryID else {
            throw AppError.message(L10n.t("El borrador no coincide con su carpeta."))
        }
        return document
    }

    func summaries() -> [DraftSummary] {
        guard let items = try? fm.contentsOfDirectory(
            at: AppPaths.draftsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var result: [DraftSummary] = []
        for item in items {
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
            guard UUID(uuidString: item.lastPathComponent) != nil else { continue }
            guard let document = try? load(from: item) else { continue }
            result.append(
                DraftSummary(
                    id: document.id,
                    directory: item,
                    profileName: document.profile.name,
                    pageCount: document.pages.count,
                    documentCount: document.documentCount,
                    modifiedAt: document.modifiedAt,
                    sizeBytes: size(of: item)
                )
            )
        }
        return result.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func delete(_ summary: DraftSummary) throws {
        try deleteDirectory(summary.directory)
    }

    func deleteDirectory(_ directory: URL) throws {
        let draftsPath = AppPaths.draftsDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        let targetPath = directory.resolvingSymlinksInPath().standardizedFileURL.path
        guard targetPath.hasPrefix(draftsPath + "/") else {
            throw AppError.message(L10n.t("Se ha intentado borrar una carpeta que no es un borrador."))
        }
        try fm.removeItem(at: directory)
    }

    func pageDirectory(documentID: UUID, pageID: UUID) -> URL {
        AppPaths.draftDirectory(for: documentID)
            .appendingPathComponent("pages", isDirectory: true)
            .appendingPathComponent(pageID.uuidString, isDirectory: true)
    }

    func fileURL(_ relativePath: String, documentID: UUID) -> URL {
        let root = AppPaths.draftDirectory(for: documentID).standardizedFileURL
        let candidate = root.appendingPathComponent(relativePath).standardizedFileURL
        guard candidate.path == root.path || candidate.path.hasPrefix(root.path + "/") else {
            // Ruta manipulada en el manifiesto: se devuelve una ruta inerte
            // dentro del borrador para que la lectura falle sin salir de él.
            return root.appendingPathComponent(".invalid-path")
        }
        return candidate
    }

    func relativePath(from url: URL, documentID: UUID) -> String {
        let root = AppPaths.draftDirectory(for: documentID).standardizedFileURL.path
        let path = url.standardizedFileURL.path
        if path.hasPrefix(root + "/") {
            return String(path.dropFirst(root.count + 1))
        }
        return url.lastPathComponent
    }

    func size(of directory: URL) -> Int64 {
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            if let value = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(value)
            }
        }
        return total
    }

    func size(of document: ScanDocument) -> Int64 {
        size(of: AppPaths.draftDirectory(for: document.id))
    }
}

enum AppError: LocalizedError, Identifiable {
    case message(String)
    case tool(String, Int32, String)

    var id: String { localizedDescription }

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        case .tool(let name, let code, let output):
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
            if detail.isEmpty {
                return L10n.t("%@ terminó con código %d.", name, code)
            }
            return L10n.t("%@ terminó con código %d:\n%@", name, code, detail)
        }
    }
}
