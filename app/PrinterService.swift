import Foundation
import Combine

struct ConfigurablePrinter: Identifiable, Decodable, Equatable {
    var uri: String
    var model: String
    var wifiConfig: Int
    var supported: Bool

    var id: String { uri }
}

struct WiFiNetworkInfo: Identifiable, Decodable, Equatable {
    var ssid: String
    var security: String
    var mode: String
    var signal: Int
    var dbm: Int
    var channel: Int

    var id: String { "\(ssid)|\(security)|\(channel)|\(dbm)" }

    var displayName: String {
        let securityText = security == "None" ? L10n.t("abierta") : security
        return "\(ssid) · \(securityText) · \(signal)/5"
    }
}

struct WiFiScanResult {
    var networks: [WiFiNetworkInfo]
    var mac: String
}

struct WiFiSetupResult: Decodable {
    var connected: Bool
    var associated: Bool
    var ssid: String
    var mac: String
    var ip: String
    var addressMode: String
    var message: String

    var isLinkLocal: Bool {
        ip.hasPrefix("169.254.")
    }
}

@MainActor
final class PrinterService: ObservableObject {
    private let tool: URL
    private let decoder = JSONDecoder()

    init(tool: URL = AppPaths.tools.wifi) {
        self.tool = tool
    }

    func listPrinters() async throws -> [ConfigurablePrinter] {
        let output = try await run(["list", "--json"])
        let payload = try decode(ListPayload.self, from: output.stdout, status: output.status, stderr: output.stderr)
        return payload.devices
    }

    func scanNetworks(deviceURI: String) async throws -> WiFiScanResult {
        let output = try await run(["scan", "--device", deviceURI, "--json"])
        let payload = try decode(ScanPayload.self, from: output.stdout, status: output.status, stderr: output.stderr)
        return WiFiScanResult(networks: payload.networks, mac: payload.mac ?? "")
    }

    func connect(deviceURI: String, ssid: String, password: String) async throws -> WiFiSetupResult {
        let output = try await run(
            ["connect", "--device", deviceURI, "--ssid", ssid, "--password-stdin", "--json"],
            stdin: password
        )
        let payload = try decode(ConnectPayload.self, from: output.stdout, status: output.status, stderr: output.stderr)
        return WiFiSetupResult(
            connected: payload.connected ?? false,
            associated: payload.associated ?? false,
            ssid: payload.ssid ?? ssid,
            mac: payload.mac ?? "",
            ip: payload.ip ?? "",
            addressMode: payload.addressMode ?? "",
            message: payload.message ?? ""
        )
    }

    func status(deviceURI: String) async throws -> WiFiSetupResult {
        let output = try await run(["status", "--device", deviceURI, "--json"])
        let payload = try decode(ConnectPayload.self, from: output.stdout, status: output.status, stderr: output.stderr)
        return WiFiSetupResult(
            connected: payload.connected ?? false,
            associated: payload.associated ?? false,
            ssid: payload.ssid ?? "",
            mac: payload.mac ?? "",
            ip: payload.ip ?? "",
            addressMode: payload.addressMode ?? "",
            message: payload.message ?? ""
        )
    }

    private func run(_ arguments: [String], stdin: String? = nil) async throws -> ToolOutput {
        guard FileManager.default.isExecutableFile(atPath: tool.path) else {
            throw AppError.message(L10n.t("No se encontró hp-wificonfig. Reinstala la app o compila la herramienta de configuración WiFi."))
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let outputPipe = Pipe()
                let errorPipe = Pipe()
                let inputPipe = Pipe()
                process.executableURL = self.tool
                process.arguments = arguments
                process.standardOutput = outputPipe
                process.standardError = errorPipe
                process.standardInput = inputPipe

                do {
                    try process.run()
                    if let stdin {
                        try? inputPipe.fileHandleForWriting.write(contentsOf: Data((stdin + "\n").utf8))
                    }
                    try? inputPipe.fileHandleForWriting.close()
                    process.waitUntilExit()
                    let stdoutData = (try? outputPipe.fileHandleForReading.readToEnd()) ?? Data()
                    let stderrData = (try? errorPipe.fileHandleForReading.readToEnd()) ?? Data()
                    continuation.resume(returning: ToolOutput(
                        status: process.terminationStatus,
                        stdout: String(data: stdoutData, encoding: .utf8) ?? "",
                        stderr: String(data: stderrData, encoding: .utf8) ?? ""
                    ))
                } catch {
                    continuation.resume(throwing: AppError.message(L10n.t("No se pudo ejecutar la herramienta de configuración WiFi: %@", error.localizedDescription)))
                }
            }
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from stdout: String, status: Int32, stderr: String) throws -> T {
        let data = Data(stdout.utf8)
        if let payload = try? decoder.decode(ErrorPayload.self, from: data), payload.ok == false {
            throw AppError.message(payload.error.map { L10n.t($0) } ?? L10n.t("La configuración WiFi devolvió un error."))
        }
        guard let value = try? decoder.decode(T.self, from: data) else {
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if !detail.isEmpty {
                throw AppError.message(detail)
            }
            let snippet = stdout
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(300)
            if snippet.isEmpty {
                throw AppError.message(L10n.t("La herramienta de configuración WiFi devolvió una respuesta inesperada (código %d).", status))
            }
            throw AppError.message(L10n.t("La herramienta de configuración WiFi devolvió una respuesta inesperada: %@", String(snippet)))
        }
        return value
    }

    private struct ToolOutput {
        var status: Int32
        var stdout: String
        var stderr: String
    }

    private struct ErrorPayload: Decodable {
        var ok: Bool
        var error: String?
    }

    private struct ListPayload: Decodable {
        var devices: [ConfigurablePrinter]
    }

    private struct ScanPayload: Decodable {
        var networks: [WiFiNetworkInfo]
        var mac: String?
    }

    private struct ConnectPayload: Decodable {
        var connected: Bool?
        var associated: Bool?
        var ssid: String?
        var mac: String?
        var ip: String?
        var addressMode: String?
        var message: String?
    }
}
