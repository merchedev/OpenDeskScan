import SwiftUI

struct SaveSummaryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @ObservedObject var session: DocumentSession

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Guardar documento")
                    .font(.title2.weight(.semibold))
                Text("Se unirán las páginas en el orden actual. El borrador se eliminará al terminar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 9) {
                InfoRow(label: L10n.t("Perfil"), value: session.profile.name)
                InfoRow(label: L10n.t("Páginas"), value: "\(session.pageCount)")
                InfoRow(label: L10n.t("Formato"), value: session.profile.format.displayName)
                InfoRow(label: L10n.t("Nombre"), value: session.outputFileName)
                InfoRow(label: L10n.t("Tamaño estimado"), value: ByteCountFormatter.string(fromByteCount: session.estimatedOutputSize, countStyle: .file))
                InfoRow(label: L10n.t("Carpeta"), value: AppPaths.scans.path)
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))

            if session.profile.format.usesOCR {
                Label(
                    session.profile.format == .pdfOCRTXT
                        ? L10n.t("El OCR se aplicará ahora, página a página, y se creará también un TXT.")
                        : L10n.t("El OCR se aplicará ahora, página a página. No se creará un TXT aparte."),
                    systemImage: "text.viewfinder"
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

                Button("Guardar documento") {
                    dismiss()
                    Task { await model.performSave() }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 540)
    }
}
