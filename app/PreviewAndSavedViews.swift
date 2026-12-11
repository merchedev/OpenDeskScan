import SwiftUI
import AppKit

struct FinalPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    var url: URL

    private var pageCount: Int {
        PDFService.pageCount(of: url)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vista previa del PDF final")
                        .font(.headline)
                    Text(pageCount == 1 ? L10n.t("%lld página · %@", pageCount, url.lastPathComponent) : L10n.t("%lld páginas · %@", pageCount, url.lastPathComponent))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("La vista es visual; el OCR se aplica al guardar.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button("Cerrar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            Divider()

            PDFKitView(url: url, continuous: true)
        }
        .frame(minWidth: 900, minHeight: 700)
    }
}

struct SavedView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    var url: URL

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(.green)

            VStack(spacing: 6) {
                Text("Documento guardado")
                    .font(.title2.weight(.semibold))
                Text(url.lastPathComponent)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Text(L10n.t("Está en %@", AppPaths.scans.path))
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack {
                Button("Mostrar en Finder") {
                    model.showInFinder(url)
                }
                Button("Cerrar") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(34)
        .frame(width: 460)
    }
}
