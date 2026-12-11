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
        dpi: Int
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
    }

    var rotation: Int { rotationDegrees ?? 0 }
    var initialRotation: Int { initialRotationDegrees ?? 0 }
}

struct ScanDocument: Identifiable, Codable, Equatable {
    var id: UUID
    var createdAt: Date
    var modifiedAt: Date
    var profile: ScanProfile
    var pages: [ScanPage]
    var title: String

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        profile: ScanProfile,
        pages: [ScanPage] = [],
        title: String = L10n.t("Documento sin título")
    ) {
        self.id = id
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.profile = profile
        self.pages = pages
        self.title = title
    }

    var isPNG: Bool { profile.format == .png }
    var pageCount: Int { pages.count }
    var canAddPages: Bool { !isPNG || pages.isEmpty }
}

struct DraftSummary: Identifiable, Equatable {
    var id: UUID
    var directory: URL
    var profileName: String
    var pageCount: Int
    var modifiedAt: Date
    var sizeBytes: Int64

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}
