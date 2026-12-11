import SwiftUI
import AppKit

enum DocumentGroupPalette {
    static let colors: [Color] = [.blue, .green, .orange, .purple, .pink, .teal, .indigo, .red]

    static func color(_ index: Int) -> Color {
        colors[index % colors.count]
    }
}

struct AppMark: View {
    var size: CGFloat = 74

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.05, green: 0.30, blue: 0.60),
                            Color(red: 0.08, green: 0.62, blue: 0.64)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "doc.text.viewfinder")
                .font(.system(size: size * 0.44, weight: .medium))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
    }
}

struct BusyOverlay: View {
    var message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.18)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                Text(message)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(radius: 18, y: 8)
        }
    }
}

struct SectionHeader: View {
    var title: String
    var trailing: AnyView?

    init(_ title: String, trailing: AnyView? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Spacer()
            if let trailing {
                trailing
            }
        }
    }
}

struct InfoRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.callout)
    }
}

struct ProfileBadge: View {
    var profile: ScanProfile

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.caption2)
            Text(profile.name)
            Text("·")
                .foregroundStyle(.tertiary)
            Text(profile.shortSummary)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }
}

struct DraftCard: View {
    var draft: DraftSummary
    var onRecover: () -> Void
    var onDiscard: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(draft.profileName)
                    .font(.headline)
                Text(draftDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Recuperar", action: onRecover)
                .buttonStyle(.borderedProminent)
            Button {
                onDiscard()
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Descartar borrador")
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5))
        )
    }

    private var draftDescription: String {
        if draft.documentCount > 1 {
            return L10n.t(
                "%lld documentos · %lld páginas · %@ · %@",
                draft.documentCount,
                draft.pageCount,
                draft.sizeText,
                draft.modifiedAt.formatted(date: .abbreviated, time: .shortened)
            )
        }
        return draft.pageCount == 1
            ? L10n.t("%lld página · %@ · %@", draft.pageCount, draft.sizeText, draft.modifiedAt.formatted(date: .abbreviated, time: .shortened))
            : L10n.t("%lld páginas · %@ · %@", draft.pageCount, draft.sizeText, draft.modifiedAt.formatted(date: .abbreviated, time: .shortened))
    }
}

struct EmptyStateView: View {
    var icon: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }
}

struct StatusBarView: View {
    @ObservedObject var session: DocumentSession

    var body: some View {
        HStack(spacing: 14) {
            if session.isBatch {
                Label(session.documentCount == 1 ? L10n.t("1 documento") : L10n.t("%lld documentos", session.documentCount), systemImage: "doc.on.doc")
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(session.pageCount == 1 ? L10n.t("1 página") : L10n.t("%lld páginas", session.pageCount))
                    .foregroundStyle(.secondary)
            } else {
                Label(session.pageCount == 1 ? L10n.t("1 página") : L10n.t("%lld páginas", session.pageCount), systemImage: "doc.on.doc")
            }
            Text("·")
                .foregroundStyle(.tertiary)
            Text(ByteCountFormatter.string(fromByteCount: session.draftSize, countStyle: .file))
                .foregroundStyle(.secondary)
            Text("·")
                .foregroundStyle(.tertiary)
            Text("Borrador guardado")
                .foregroundStyle(.secondary)
            if let error = session.autosaveError {
                Text("·")
                    .foregroundStyle(.tertiary)
                Label("No se pudo autoguardar", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .help(error)
            }
            Spacer()
            if let page = session.selectedPage {
                Text(L10n.t("%@ · %@ · %lld ppp", session.currentLocationTitle, page.displayPaperShortName, page.dpi))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
    }
}
