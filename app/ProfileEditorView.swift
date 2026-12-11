import SwiftUI

struct ProfileEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel

    let context: ProfileEditorContext

    @State private var name: String
    @State private var color: ScanColor
    @State private var dpiSelection: Int
    @State private var customDPI: String
    @State private var format: ScanFormat
    @State private var quality: Int
    @State private var saveAsProfile: Bool

    private static let commonDPI = [75, 100, 150, 200, 300, 600, 1200]

    init(context: ProfileEditorContext) {
        self.context = context
        let source: ScanProfile
        if let existing = context.profile {
            source = existing
        } else if context.isManual {
            source = ScanProfile.manual
        } else {
            source = ScanProfile(name: "")
        }
        _name = State(initialValue: source.name)
        _color = State(initialValue: source.color)
        if Self.commonDPI.contains(source.dpi) {
            _dpiSelection = State(initialValue: source.dpi)
            _customDPI = State(initialValue: "")
        } else {
            _dpiSelection = State(initialValue: -1)
            _customDPI = State(initialValue: "\(source.dpi)")
        }
        _format = State(initialValue: source.format)
        _quality = State(initialValue: source.quality)
        _saveAsProfile = State(initialValue: !context.isManual)
    }

    private var effectiveDPI: Int? {
        if dpiSelection == -1 {
            return Int(customDPI.trimmingCharacters(in: .whitespaces))
        }
        return dpiSelection
    }

    private var isManualWithoutSaving: Bool {
        context.isManual && !saveAsProfile
    }

    private var title: String {
        if context.isManual { return L10n.t("Ajustes manuales") }
        return context.profile == nil ? L10n.t("Nuevo perfil") : L10n.t("Editar perfil")
    }

    private var actionTitle: String {
        if context.isManual { return L10n.t("Escanear con estos ajustes") }
        return context.profile == nil ? L10n.t("Crear perfil") : L10n.t("Guardar cambios")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.title2.weight(.semibold))
                    Text("El tamaño de papel no forma parte del perfil: se elige en cada escaneo.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(24)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if context.isManual {
                        Toggle("Guardar estos ajustes como perfil", isOn: $saveAsProfile)
                    }

                    if !isManualWithoutSaving {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Nombre")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("Nombre del perfil", text: $name)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 420)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Color")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Color", selection: $color) {
                            ForEach(ScanColor.allCases) { value in
                                Text(value.displayName).tag(value)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 300)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Resolución")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Picker("Resolución", selection: $dpiSelection) {
                                ForEach(Self.commonDPI, id: \.self) { value in
                                    Text(L10n.t("%lld ppp", value)).tag(value)
                                }
                                Text("Otra…").tag(-1)
                            }
                            .labelsHidden()
                            .frame(width: 170)

                            if dpiSelection == -1 {
                                TextField("ppp", text: $customDPI)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 90)
                                Text("ppp")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text("300 ppp es lo normal para documentos. 600 o 1200 tardan más.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Formato")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Formato", selection: $format) {
                            ForEach(ScanFormat.allCases) { value in
                                Text(value.displayName).tag(value)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 260)

                        Text(formatDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 480, alignment: .leading)
                    }

                    if format.usesOCR {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Calidad del PDF")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Picker("Calidad", selection: $quality) {
                                ForEach([60, 65, 70, 75, 80, 85, 95, 100], id: \.self) { value in
                                    Text(qualityLabel(value)).tag(value)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 200)
                        }
                    }

                    summaryCard
                }
                .padding(24)
                .frame(maxWidth: 640, alignment: .leading)
            }

            Divider()

            HStack {
                if context.isManual {
                    Text("Si no guardas el perfil, solo se usará en este documento.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(actionTitle) {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(minWidth: 720, minHeight: 650)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Resumen")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(previewSummary)
                .font(.body.weight(.medium))
            Text("Tamaño/recorte: se elige al escanear cada página. Después se puede cambiar desde la página.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: 480, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }

    private var previewSummary: String {
        let dpi = effectiveDPI ?? 300
        let colorText = color.displayName
        var parts = [colorText, L10n.t("%lld ppp", dpi), format.displayName]
        if format.usesOCR { parts.append(L10n.t("Calidad %lld", quality)) }
        return parts.joined(separator: " · ")
    }

    private var formatDescription: String {
        switch format {
        case .pdfOCR:
            return L10n.t("PDF buscable con OCR. No crea un archivo de texto aparte.")
        case .pdfOCRTXT:
            return L10n.t("PDF buscable con OCR y además un archivo .txt con el texto de todas las páginas.")
        case .pdf:
            return L10n.t("Solo imagen dentro del PDF, sin OCR.")
        case .png:
            return L10n.t("Imagen PNG. Como máximo una página por documento.")
        }
    }

    private func qualityLabel(_ value: Int) -> String {
        switch value {
        case 60: return L10n.t("60 (muy pequeña)")
        case 85: return L10n.t("85 (normal)")
        case 95: return L10n.t("95 (alta)")
        case 100: return L10n.t("100 (sin pérdida)")
        default: return "\(value)"
        }
    }

    private func save() {
        guard let dpi = effectiveDPI, dpi >= 75, dpi <= 1200 else {
            model.showError(AppError.message(L10n.t("La resolución debe estar entre 75 y 1200 ppp.")))
            return
        }

        let trimmedName: String
        if isManualWithoutSaving {
            trimmedName = L10n.t("Ajustes manuales")
        } else {
            trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let error = model.validateProfileName(trimmedName, excluding: context.profile?.id) {
                model.showError(AppError.message(error))
                return
            }
        }

        let profile = ScanProfile(
            id: context.profile?.id ?? UUID(),
            name: trimmedName,
            color: color,
            dpi: dpi,
            format: format,
            quality: quality
        )

        if context.isManual {
            if saveAsProfile {
                model.saveProfile(profile, isNew: true)
            }
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                model.requestScan(profile: profile)
            }
        } else {
            model.saveProfile(profile, isNew: context.profile == nil)
            dismiss()
        }
    }
}
