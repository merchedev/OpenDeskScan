import SwiftUI

struct ScanOptionsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var scannerSettings = ScannerSettings.shared

    var profile: ScanProfile
    var insertAfter: UUID?
    var startsDocument: Bool

    @State private var paper: PaperSize = .automatic

    private var title: String {
        if startsDocument { return L10n.t("Empezar documento") }
        return insertAfter == nil ? L10n.t("Añadir página al final") : L10n.t("Insertar página")
    }

    private var actionTitle: String {
        if startsDocument { return L10n.t("Escanear") }
        return insertAfter == nil ? L10n.t("Añadir al final") : L10n.t("Insertar página")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text("Elige el tamaño o recorte antes de escanear. Después podrás cambiarlo desde la página.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Tamaño / recorte")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker("Tamaño / recorte", selection: $paper) {
                    ForEach(PaperSize.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .labelsHidden()
                .frame(width: 280)

                Text(L10n.t(description(for: paper)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 430, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 8) {
                ProfileBadge(profile: profile)
                Text("Esta ventana solo se abre desde las acciones con opciones. Los escaneos normales usan Automático directamente.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Image(systemName: scannerSettings.connection.systemImage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(L10n.t("Conexión: %@", scannerSettings.summary))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Cambiar…") {
                    model.openScannerSetup()
                }
                .buttonStyle(.link)
                .font(.caption)
            }

            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .font(.caption)
                Text(
                    profile.format.usesOCR
                        ? L10n.t("El OCR se aplicará a la página al guardar el documento, no al escanear.")
                        : L10n.t("Este perfil no usa OCR; la página se guardará tal como la ves.")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(actionTitle) {
                    if startsDocument {
                        model.performStartScan(profile: profile, paper: paper)
                    } else {
                        model.performScan(paper: paper, insertAfter: insertAfter)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func description(for paper: PaperSize) -> String {
        switch paper {
        case .automatic:
            return "Detecta el borde del papel o del documento y conserva solo esa zona. Es la opción más rápida para tickets y hojas sueltas."
        case .a4:
            return "Recorta a 210 × 297 mm desde el lado de la hoja que deja menos borde."
        case .a5:
            return "Recorta a 148 × 210 mm y comprueba que el contenido quepa."
        case .photo:
            return "Detecta el contenido para fotos y recibos sin forzar un tamaño de papel."
        case .full:
            return "Conserva toda la superficie escaneada, sin recortar."
        case .free:
            return "Escanea la página completa y abre el editor de recorte al terminar."
        }
    }
}
