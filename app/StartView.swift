import SwiftUI
import AppKit

struct StartView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var scannerSettings = ScannerSettings.shared

    private var selectedProfile: ScanProfile? {
        model.selectedProfile
    }

    var body: some View {
        HSplitView {
            profileSidebar
                .frame(minWidth: 270, idealWidth: 310, maxWidth: 360)
            startPanel
                .frame(minWidth: 660)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.activeSheet = .profileEditor(.newProfile)
                } label: {
                    Label("Nuevo perfil", systemImage: "plus")
                }
                .help("Crear un perfil de escaneo")

                Button {
                    if let profile = selectedProfile {
                        model.activeSheet = .profileEditor(.edit(profile))
                    }
                } label: {
                    Label("Editar perfil", systemImage: "slider.horizontal.3")
                }
                .disabled(selectedProfile == nil)

                Button {
                    model.openScansFolder()
                } label: {
                    Label("Abrir escaneos", systemImage: "folder")
                }
            }
        }
        .navigationTitle("OpenDeskScan")
        .onAppear {
            model.reloadProfiles()
            model.reloadDrafts()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                model.offerLegacyScanFolderIfNeeded()
            }
        }
    }

    private var profileSidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Perfiles")
                    .font(.title3.weight(.semibold))
                Spacer()
                Button {
                    model.activeSheet = .profileEditor(.newProfile)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Nuevo perfil")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            if model.profiles.isEmpty {
                EmptyStateView(
                    icon: "person.crop.rectangle.stack",
                    title: L10n.t("Sin perfiles"),
                    message: L10n.t("Crea un perfil para guardar color, resolución, formato y calidad.")
                )
            } else {
                List(selection: $model.selectedProfileID) {
                    ForEach(model.profiles) { profile in
                        ProfileListRow(profile: profile)
                            .tag(profile.id)
                            .contextMenu {
                                Button("Editar…") {
                                    model.activeSheet = .profileEditor(.edit(profile))
                                }
                                Button("Duplicar") {
                                    var copy = profile
                                    copy.id = UUID()
                                    copy.name = L10n.t("%@ copia", profile.name)
                                    model.saveProfile(copy, isNew: true)
                                }
                                Divider()
                                Button("Eliminar…", role: .destructive) {
                                    model.deleteProfile(profile)
                                }
                            }
                    }
                }
                .listStyle(.sidebar)
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    if let profile = selectedProfile {
                        model.activeSheet = .profileEditor(.edit(profile))
                    }
                } label: {
                    Label("Editar", systemImage: "pencil")
                }
                .disabled(selectedProfile == nil)

                Button {
                    if let profile = selectedProfile {
                        model.deleteProfile(profile)
                    }
                } label: {
                    Label("Eliminar", systemImage: "trash")
                }
                .disabled(selectedProfile == nil)

                Spacer()
            }
            .padding(12)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private var startPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                hero

                if let profile = selectedProfile {
                    selectedProfileCard(profile)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Empieza con un perfil")
                            .font(.title2.weight(.semibold))
                        Text("Un perfil guarda color, resolución, formato y calidad. El tamaño de papel se elige aparte y se puede ajustar en cada escaneo.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Button("Crear perfil…") {
                                model.activeSheet = .profileEditor(.newProfile)
                            }
                            .buttonStyle(.borderedProminent)
                            Button("Usar ajustes manuales") {
                                model.activeSheet = .profileEditor(.manual)
                            }
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                }

                if !model.drafts.isEmpty {
                    draftsSection
                }

                footerInfo
            }
            .padding(32)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 18) {
            AppMark(size: 74)

            VStack(alignment: .leading, spacing: 6) {
                Text("OpenDeskScan")
                    .font(.largeTitle.weight(.semibold))
                Text("Escanea, revisa y guarda tus documentos en macOS.")
                    .font(.title3)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Image(systemName: scannerSettings.connection.systemImage)
                    Text(L10n.t("Escáner: %@", scannerSettings.summary))
                    Button("Cambiar…") {
                        model.openScannerSetup()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func selectedProfileCard(_ profile: ScanProfile) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Perfil seleccionado")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    Text(profile.name)
                        .font(.title2.weight(.semibold))
                    Text(profile.summary)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
            }

            Divider()

            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tamaño de papel")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Label("Automático por defecto · Opciones antes de escanear", systemImage: "crop")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Button {
                        model.requestScan(profile: profile)
                    } label: {
                        Label("Escanear", systemImage: "scanner")
                            .frame(minWidth: 120)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)

                    Button("Escanear con opciones…") {
                        model.requestStartScanWithOptions(profile: profile)
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }

            HStack(spacing: 10) {
                Button {
                    model.requestSplitScan()
                } label: {
                    Label("Escanear y dividir…", systemImage: "rectangle.split.2x1")
                }
                Text("Varios tickets o varias páginas en una sola pasada.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.caption)
                Text("El perfil queda fijado al empezar el documento. Solo cambia el tamaño de papel por página.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("Usar ajustes manuales") {
                    model.activeSheet = .profileEditor(.manual)
                }
                .buttonStyle(.link)
                Spacer()
            }
        }
        .padding(22)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45))
        )
    }

    private var draftsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Borradores sin terminar")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("\(model.drafts.count)")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.drafts) { draft in
                DraftCard(
                    draft: draft,
                    onRecover: { model.recoverDraft(draft) },
                    onDiscard: { model.discardDraft(draft) }
                )
            }
        }
    }

    private var displayScanFolder: String {
        let home = NSHomeDirectory()
        return model.scanFolderPath.replacingOccurrences(of: home, with: "~")
    }

    private var footerInfo: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack(spacing: 12) {
                Button {
                    model.openScansFolder()
                } label: {
                    Label("Abrir carpeta de escaneos", systemImage: "folder")
                }
                Button {
                    model.openPrinterSetup()
                } label: {
                    Label("Configurar impresora WiFi", systemImage: "printer")
                }
                Button {
                    model.openPrintSetup()
                } label: {
                    Label("Añadir impresora por IP", systemImage: "network")
                }
                Spacer()
            }
            HStack(spacing: 4) {
                Text(L10n.t("Escaneos: %@", displayScanFolder))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button("Cambiar…") {
                    model.chooseScanFolder()
                }
                .buttonStyle(.link)
                .font(.caption)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Text("Los perfiles se guardan en ~/Library/Application Support/OpenDeskScan. Los borradores se recuperan al volver a abrir la app.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct ProfileListRow: View {
    var profile: ScanProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(profile.name)
                .font(.body.weight(.medium))
            Text(profile.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}
