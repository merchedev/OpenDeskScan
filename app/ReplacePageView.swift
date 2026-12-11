import SwiftUI

struct ReplacePageView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @ObservedObject var session: DocumentSession

    var pageID: UUID
    @State private var paper: PaperSize

    init(session: DocumentSession, pageID: UUID) {
        self.session = session
        self.pageID = pageID
        _paper = State(initialValue: .automatic)
    }

    private var pageNumber: Int? {
        guard let index = session.pages.firstIndex(where: { $0.id == pageID }) else { return nil }
        return index + 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("Reemplazar página %lld", pageNumber ?? 0))
                    .font(.title2.weight(.semibold))
                Text("Se volverá a escanear una hoja y ocupará el mismo lugar. Si el escaneo falla, la página actual no se toca.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Tamaño / recorte para la nueva hoja")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Tamaño", selection: $paper) {
                    ForEach(PaperSize.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .labelsHidden()
                .frame(width: 260)
            }

            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.caption)
                Text(L10n.t("Se usarán los ajustes del perfil “%@”.", session.profile.name))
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

                Button("Reemplazar") {
                    model.performReplace(pageID: pageID, paper: paper)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }
}
