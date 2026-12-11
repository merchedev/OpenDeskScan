import Foundation
import CoreGraphics

// MARK: - Ajustes de escaneo

enum ScanColor: String, Codable, CaseIterable, Identifiable {
    case color = "Color"
    case gray = "Gray"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .color: return L10n.t("Color")
        case .gray: return L10n.t("Gris / B&N")
        }
    }
}

enum ScanFormat: String, Codable, CaseIterable, Identifiable {
    case pdfOCR = "PDF + OCR"
    case pdfOCRTXT = "PDF + OCR + TXT"
    case pdf = "PDF"
    case png = "PNG"

    var id: String { rawValue }

    var isPDF: Bool { self != .png }
    var usesOCR: Bool { self == .pdfOCR || self == .pdfOCRTXT }
    var wantsTXT: Bool { self == .pdfOCRTXT }

    var displayName: String { L10n.t(rawValue) }
}

enum PaperSize: String, Codable, CaseIterable, Identifiable {
    case automatic = "Automático"
    case a4 = "A4"
    case a5 = "A5"
    case photo = "Foto / recibo"
    case full = "Página completa"
    case free = "Libre (recortar después)"

    var id: String { rawValue }

    var cropMode: String? {
        switch self {
        case .automatic: return "detect"
        case .a4: return "a4"
        case .a5: return "a5"
        case .photo: return "content"
        case .full, .free: return nil
        }
    }

    var displayName: String { L10n.t(rawValue) }

    var shortName: String {
        switch self {
        case .automatic: return L10n.t("Automático")
        case .a4: return "A4"
        case .a5: return "A5"
        case .photo: return L10n.t("Foto/recibo")
        case .full: return L10n.t("Completa")
        case .free: return L10n.t("Libre")
        }
    }
}

struct ScanProfile: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var color: ScanColor
    var dpi: Int
    var format: ScanFormat
    var quality: Int

    init(
        id: UUID = UUID(),
        name: String,
        color: ScanColor = .color,
        dpi: Int = 300,
        format: ScanFormat = .pdfOCR,
        quality: Int = 85
    ) {
        self.id = id
        self.name = name
        self.color = color
        self.dpi = dpi
        self.format = format
        self.quality = quality
    }

    var summary: String {
        var parts = [color.displayName, L10n.t("%lld ppp", dpi), format.displayName]
        if format.usesOCR {
            parts.append(L10n.t("Calidad %lld", quality))
        }
        return parts.joined(separator: " · ")
    }

    var shortSummary: String {
        "\(color == .color ? L10n.t("Color") : L10n.t("Gris")) · \(L10n.t("%lld ppp", dpi)) · \(format.displayName)"
    }

    static let manual = ScanProfile(name: L10n.t("Ajustes manuales"))
}

enum OCRState: String, Codable {
    case none
    case pending
    case done
    case failed
}

// MARK: - Página y documento

struct ScanGroup: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String

    init(id: UUID = UUID(), title: String) {
        self.id = id
        self.title = title
    }
}

struct ScanPage: Identifiable, Codable, Equatable {
    var id: UUID
    /// PDF original sin editar, relativo a la carpeta del borrador.
    var originalPDF: String?
    /// PDF que se usa para previsualizar y guardar.
    var derivedPDF: String?
    /// Imagen original para perfiles PNG, relativa a la carpeta del borrador.
    var originalImage: String?
    /// Imagen final para perfiles PNG.
    var image: String?
    /// Escaneo completo sin recortar, relativo a la carpeta del borrador.
    /// Permite ampliar el recorte o recalcular el tamaño sin perder espacio.
    var sourceImage: String?
    /// Rotación acumulada respecto al escaneo completo, en grados.
    var rotationDegrees: Int?
    /// Recorte actual respecto al escaneo completo ya rotado (origen arriba-izquierda).
    var cropNormalized: CGRect?
    /// Recorte y rotación iniciales, para Restablecer.
    var initialCropNormalized: CGRect?
    var initialRotationDegrees: Int?
    var initialPaperSize: PaperSize?
    /// Texto OCR de la versión actual.
    var text: String?
    /// Texto OCR original, para restablecer.
    var originalText: String?
    var paperSize: PaperSize
    var createdAt: Date
    var isEdited: Bool
    var ocrState: OCRState
    var dpi: Int
    /// Documento (grupo) al que pertenece la página dentro de un lote.
    /// `nil` en documentos normales y en borradores antiguos.
    var groupID: UUID?

    init(
        id: UUID = UUID(),
        originalPDF: String? = nil,
        derivedPDF: String? = nil,
        originalImage: String? = nil,
        image: String? = nil,
        sourceImage: String? = nil,
        rotationDegrees: Int? = nil,
        cropNormalized: CGRect? = nil,
        initialCropNormalized: CGRect? = nil,
        initialRotationDegrees: Int? = nil,
        initialPaperSize: PaperSize? = nil,
        text: String? = nil,
        originalText: String? = nil,
        paperSize: PaperSize,
        createdAt: Date = Date(),
        isEdited: Bool = false,
        ocrState: OCRState,
        dpi: Int,
        groupID: UUID? = nil
    ) {
        self.id = id
        self.originalPDF = originalPDF
        self.derivedPDF = derivedPDF
        self.originalImage = originalImage
        self.image = image
        self.sourceImage = sourceImage
        self.rotationDegrees = rotationDegrees
        self.cropNormalized = cropNormalized
        self.initialCropNormalized = initialCropNormalized
        self.initialRotationDegrees = initialRotationDegrees
        self.initialPaperSize = initialPaperSize
        self.text = text
        self.originalText = originalText
        self.paperSize = paperSize
        self.createdAt = createdAt
        self.isEdited = isEdited
        self.ocrState = ocrState
        self.dpi = dpi
        self.groupID = groupID
    }

    var rotation: Int { rotationDegrees ?? 0 }
    var initialRotation: Int { initialRotationDegrees ?? 0 }

    /// Una página creada dividiendo un escaneo se presenta como “Área
    /// dividida” hasta que se edita; después usa el nombre normal del papel.
    var isSplitArea: Bool {
        paperSize == .free
            && initialPaperSize == .free
            && initialCropNormalized != nil
            && !isEdited
    }

    var displayPaperName: String {
        isSplitArea ? L10n.t("Área dividida") : paperSize.displayName
    }

    var displayPaperShortName: String {
        isSplitArea ? L10n.t("Área dividida") : paperSize.shortName
    }
}

struct ScanDocument: Identifiable, Codable, Equatable {
    var id: UUID
    var createdAt: Date
    var modifiedAt: Date
    var profile: ScanProfile
    var pages: [ScanPage]
    var title: String
    /// Grupos del lote. `nil` o vacío = documento normal de un solo archivo.
    /// Es opcional para poder abrir borradores creados antes de esta versión.
    var groups: [ScanGroup]?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        profile: ScanProfile,
        pages: [ScanPage] = [],
        title: String = L10n.t("Documento sin título"),
        groups: [ScanGroup]? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.profile = profile
        self.pages = pages
        self.title = title
        self.groups = groups
    }

    var isPNG: Bool { profile.format == .png }
    var pageCount: Int { pages.count }
    var canAddPages: Bool { !isPNG || pages.isEmpty }
    var isBatch: Bool { !(groups ?? []).isEmpty }

    var documentCount: Int {
        guard isBatch, let groups else { return pages.isEmpty ? 0 : 1 }
        let validIDs = Set(groups.map(\.id))
        let used = Set(pages.compactMap(\.groupID))
        let inGroups = groups.filter { used.contains($0.id) }.count
        let hasOrphans = pages.contains { page in
            guard let groupID = page.groupID else { return true }
            return !validIDs.contains(groupID)
        }
        return inGroups + (hasOrphans ? 1 : 0)
    }
}

struct ScanPart: Identifiable {
    var id: UUID
    var group: ScanGroup?
    var pages: [ScanPage]

    var title: String {
        group?.title ?? L10n.t("Documento")
    }

    var pageCount: Int { pages.count }
}

struct DraftSummary: Identifiable, Equatable {
    var id: UUID
    var directory: URL
    var profileName: String
    var pageCount: Int
    var documentCount: Int
    var modifiedAt: Date
    var sizeBytes: Int64

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}
