import Foundation

final class ProfileStore {
    private let decoder = JSONDecoder()
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    func load() throws -> [ScanProfile] {
        try AppPaths.ensureDirectories()
        let fm = FileManager.default

        if fm.fileExists(atPath: AppPaths.profilesFile.path) {
            let data = try Data(contentsOf: AppPaths.profilesFile)
            return try decoder.decode([ScanProfile].self, from: data)
        }

        if fm.fileExists(atPath: AppPaths.legacyProfilesFile.path) {
            let migrated = try migrateLegacyProfiles()
            try save(migrated)
            return migrated
        }

        return []
    }

    func save(_ profiles: [ScanProfile]) throws {
        try AppPaths.ensureDirectories()
        let data = try encoder.encode(profiles)
        try data.write(to: AppPaths.profilesFile, options: .atomic)
    }

    func validate(name: String, profiles: [ScanProfile], excluding id: UUID?) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return L10n.t("El nombre no puede estar vacío.")
        }
        if trimmed.contains("|") || trimmed.contains("\n") || trimmed.contains("\r") {
            return L10n.t("El nombre no puede contener “|” ni saltos de línea.")
        }
        if profiles.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame && $0.id != id }) {
            return L10n.t("Ya existe un perfil con ese nombre.")
        }
        return nil
    }

    private func migrateLegacyProfiles() throws -> [ScanProfile] {
        let text = try String(contentsOf: AppPaths.legacyProfilesFile, encoding: .utf8)
        var result: [ScanProfile] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let parts = line.components(separatedBy: "|")
            guard parts.count >= 5 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            guard let dpi = Int(parts[2]), dpi >= 75, dpi <= 2400 else { continue }
            guard let format = ScanFormat(rawValue: parts[3]) else { continue }
            let quality = Int(parts[4]) ?? 85
            let color: ScanColor = parts[1] == "Gray" ? .gray : .color
            if result.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                continue
            }
            result.append(ScanProfile(name: name, color: color, dpi: dpi, format: format, quality: quality))
        }

        return result
    }
}
