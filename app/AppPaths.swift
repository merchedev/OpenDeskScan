import Foundation
import AppKit

struct ToolPaths {
    var scan: URL
    var crop: URL
    var ocr: URL
    var merge: URL
    var wifi: URL

    static var current: ToolPaths {
        #if ESCANEAR_TESTING
        let environment = ProcessInfo.processInfo.environment
        if let directory = environment["ESCANEAR_TOOLS_DIR"], !directory.isEmpty {
            let base = URL(fileURLWithPath: directory, isDirectory: true)
            return ToolPaths(
                scan: base.appendingPathComponent("hp-scan"),
                crop: base.appendingPathComponent("hp-crop"),
                ocr: base.appendingPathComponent("hp-ocr"),
                merge: base.appendingPathComponent("hp-merge"),
                wifi: base.appendingPathComponent("hp-wificonfig")
            )
        }
        #endif
        let base = URL(fileURLWithPath: "/Library/Printers/hplip", isDirectory: true)
        return ToolPaths(
            scan: base.appendingPathComponent("hp-scan"),
            crop: base.appendingPathComponent("hp-crop"),
            ocr: base.appendingPathComponent("hp-ocr"),
            merge: base.appendingPathComponent("hp-merge"),
            wifi: base.appendingPathComponent("hp-wificonfig")
        )
    }
}

enum AppPaths {
    static let appFolderName = "OpenDeskScan"
    static let legacyAppFolderName = "Escanear HP F4580"
    static let scanFolderKey = "scanFolderPath"

    static var testRoot: URL? {
        #if ESCANEAR_TESTING
        guard let path = ProcessInfo.processInfo.environment["ESCANEAR_TEST_ROOT"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
        #else
        return nil
        #endif
    }

    static var applicationSupport: URL {
        if let root = testRoot {
            return root.appendingPathComponent("Application Support/\(appFolderName)", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent(appFolderName, isDirectory: true)
    }

    static var legacyApplicationSupport: URL {
        if let root = testRoot {
            return root.appendingPathComponent("Application Support/\(legacyAppFolderName)", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent(legacyAppFolderName, isDirectory: true)
    }

    static var picturesDirectory: URL {
        if let root = testRoot {
            return root.appendingPathComponent("Pictures", isDirectory: true)
        }
        return FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Pictures", isDirectory: true)
    }

    static var scans: URL {
        if let custom = UserDefaults.standard.string(forKey: scanFolderKey), !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        if let root = testRoot {
            return root.appendingPathComponent("Pictures/\(appFolderName)", isDirectory: true)
        }
        return picturesDirectory.appendingPathComponent(appFolderName, isDirectory: true)
    }

    static var legacyScans: URL {
        picturesDirectory.appendingPathComponent("Escaneos", isDirectory: true)
    }

    static var isUsingDefaultScanFolder: Bool {
        let custom = UserDefaults.standard.string(forKey: scanFolderKey) ?? ""
        return custom.isEmpty
    }

    static func setScanFolder(_ url: URL?) {
        if let url {
            UserDefaults.standard.set(url.path, forKey: scanFolderKey)
        } else {
            UserDefaults.standard.removeObject(forKey: scanFolderKey)
        }
    }

    static var profilesFile: URL {
        applicationSupport.appendingPathComponent("profiles.json")
    }

    static var legacyProfilesFile: URL {
        applicationSupport.appendingPathComponent("profiles.txt")
    }

    static var draftsDirectory: URL {
        applicationSupport.appendingPathComponent("Drafts", isDirectory: true)
    }

    static var tools: ToolPaths { ToolPaths.current }

    static func draftDirectory(for id: UUID) -> URL {
        draftsDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func ensureDirectories() throws {
        migrateLegacyDataIfNeeded()
        let fm = FileManager.default
        try createPrivateDirectory(applicationSupport)
        try createPrivateDirectory(draftsDirectory)
        if isUsingDefaultScanFolder {
            try createPrivateDirectory(scans)
        } else {
            try fm.createDirectory(at: scans, withIntermediateDirectories: true)
        }
    }

    private static func createPrivateDirectory(_ url: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    /// Copia perfiles y borradores de la versión anterior sin borrar nada.
    /// Es idempotente: solo copia lo que aún no existe en la carpeta nueva.
    static func migrateLegacyDataIfNeeded() {
        let fm = FileManager.default
        let legacy = legacyApplicationSupport
        guard fm.fileExists(atPath: legacy.path) else { return }
        try? fm.createDirectory(at: applicationSupport, withIntermediateDirectories: true)

        for name in ["profiles.json", "profiles.txt"] {
            let source = legacy.appendingPathComponent(name)
            let destination = applicationSupport.appendingPathComponent(name)
            if fm.fileExists(atPath: source.path), !fm.fileExists(atPath: destination.path) {
                try? fm.copyItem(at: source, to: destination)
            }
        }

        let legacyDrafts = legacy.appendingPathComponent("Drafts", isDirectory: true)
        let destinationDrafts = draftsDirectory
        if fm.fileExists(atPath: legacyDrafts.path), !fm.fileExists(atPath: destinationDrafts.path) {
            try? fm.copyItem(at: legacyDrafts, to: destinationDrafts)
        }
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func openScansFolder() {
        NSWorkspace.shared.open(scans)
    }
}
