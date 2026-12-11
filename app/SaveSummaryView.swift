import SwiftUI

struct SaveSummaryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @ObservedObject var session: DocumentSession

    private var batchParts: [ScanPart] {
        session.parts.filter { !$0.pages.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if session.isBatch {
                batchContent
            } else {
                singleContent
            }
        }
        .padding(24)
        .frame(width: session.isBatch ? 620 : 540)
    }

    // MARK: - Documento normal

    private var singleContent: some View {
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

            ocrNote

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
    }

    // MARK: - Lote

    private var batchContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(batchParts.count == 1
                    ? L10n.t("Guardar 1 documento")
                    : L10n.t("Guardar %lld documentos", batchParts.count))
                    .font(.title2.weight(.semibold))
                Text("Se guardará un archivo por documento. Puedes cambiar los nombres antes de guardar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("#")
                        .frame(width: 42, alignment: .leading)
                    Text("Nombre")
                    Spacer()
                    Text("Páginas")
                        .frame(width: 58, alignment: .trailing)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.bottom, 7)

                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(Array(batchParts.enumerated()), id: \.element.id) { index, part in
                            HStack(spacing: 10) {
                                HStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(DocumentGroupPalette.color(index))
                                        .frame(width: 7, height: 20)
                                    Text("\(index + 1)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .frame(width: 42, alignment: .leading)

                                VStack(alignment: .leading, spacing: 2) {
                                    TextField(L10n.t("Documento %lld", index + 1), text: titleBinding(for: part))
                                        .textFieldStyle(.roundedBorder)
                                    Text(session.outputFileName(for: part))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Text("\(part.pageCount)")
                                    .font(.callout.monospacedDigit())
                                    .frame(width: 58, alignment: .trailing)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .frame(maxHeight: 240)
            }

            VStack(spacing: 8) {
                InfoRow(label: L10n.t("Perfil"), value: session.profile.name)
                InfoRow(label: L10n.t("Documentos"), value: "\(batchParts.count)")
                InfoRow(label: L10n.t("Páginas"), value: "\(session.pageCount)")
                InfoRow(label: L10n.t("Formato"), value: session.profile.format.displayName)
                InfoRow(label: L10n.t("Tamaño estimado"), value: ByteCountFormatter.string(fromByteCount: session.estimatedOutputSize, countStyle: .file))
                InfoRow(label: L10n.t("Carpeta"), value: AppPaths.scans.path)
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))

            ocrNote

            Divider()

            HStack {
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(batchParts.count == 1
                    ? L10n.t("Guardar 1 documento")
                    : L10n.t("Guardar %lld documentos", batchParts.count)) {
                    dismiss()
                    Task { await model.performSave() }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(batchParts.isEmpty)
            }
        }
    }

    private var ocrNote: some View {
        Group {
            if session.profile.format.usesOCR {
                Label(
                    session.profile.format == .pdfOCRTXT
                        ? L10n.t("El OCR se aplicará ahora, página a página, y se creará también un TXT por documento.")
                        : L10n.t("El OCR se aplicará ahora, página a página. No se creará un TXT aparte."),
                    systemImage: "text.viewfinder"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func titleBinding(for part: ScanPart) -> Binding<String> {
        Binding(
            get: {
                session.parts.first(where: { $0.id == part.id })?.title ?? part.title
            },
            set: { value in
                session.renameGroup(part.id, title: value)
            }
        )
    }
}
