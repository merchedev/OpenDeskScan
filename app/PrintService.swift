import Foundation
import Combine
import Darwin

@MainActor
final class PrintService: ObservableObject {
    static let defaultQueueName = "HP_DeskJet_F4580_WiFi"
    static let ppdPath = "/Library/Printers/hplip/ppd/hp-deskjet_f4580_compat.ppd"
    static let filterPath = "/Library/Printers/hplip/hpcups"

    /// CUPS no permite espacios, tabuladores, "/" ni "#" en el nombre de la cola.
    static func sanitizedQueueName(_ raw: String) -> String {
        var result = ""
        var lastWasSeparator = false
        for scalar in raw.unicodeScalars {
            let allowed = scalar.isASCII
                && (CharacterSet.alphanumerics.contains(scalar)
                    || scalar == "_" || scalar == "-" || scalar == ".")
            if allowed {
                result.unicodeScalars.append(scalar)
                lastWasSeparator = false
            } else if !lastWasSeparator {
                result.append("_")
                lastWasSeparator = true
            }
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: "_.-"))
        if result.isEmpty {
            return defaultQueueName
        }
        if result.count > 120 {
            result = String(result.prefix(120))
        }
        return result
    }

    func isValidIPv4(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard !part.isEmpty,
                  part.count <= 3,
                  part.allSatisfy({ $0.isNumber }),
                  let number = Int(part),
                  0...255 ~= number else {
                return false
            }
            return true
        }
    }

    /// En producción los PPD y el filtro deben ser de root y no escribibles
    /// por otros usuarios. En los tests se permite una ruta de desarrollo.
    private static var isTesting: Bool {
        #if ESCANEAR_TESTING
        return true
        #else
        return false
        #endif
    }

    private func isRootOwnedAndNotWritable(_ path: String) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let owner = attributes[.ownerAccountID] as? NSNumber,
              let permissions = attributes[.posixPermissions] as? NSNumber else {
            return false
        }
        return owner.intValue == 0 && (permissions.intValue & 0o022) == 0
    }

    func testPort(ip: String, timeout: Int = 2) async throws -> Bool {
        guard isValidIPv4(ip) else {
            throw AppError.message(L10n.t("La dirección IP no es válida."))
        }
        let output = try await run(
            executable: "/usr/bin/nc",
            arguments: ["-z", "-G", "\(timeout)", ip, "9100"]
        )
        return output.status == 0
    }

    func addPrinter(ip: String, name: String, makeDefault: Bool) async throws -> String {
        guard isValidIPv4(ip) else {
            throw AppError.message(L10n.t("La dirección IP no es válida."))
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw AppError.message(L10n.t("Escribe un nombre para la cola de impresión."))
        }
        let queueName = Self.sanitizedQueueName(trimmedName)
        guard FileManager.default.fileExists(atPath: Self.ppdPath),
              FileManager.default.fileExists(atPath: Self.filterPath) else {
            throw AppError.message(L10n.t("No está instalado el driver de impresión. Instala OpenDeskScan de nuevo."))
        }
        if !Self.isTesting {
            guard isRootOwnedAndNotWritable(Self.ppdPath),
                  isRootOwnedAndNotWritable(Self.filterPath) else {
                throw AppError.message(L10n.t("El driver de impresión no tiene permisos seguros. Reinstala OpenDeskScan."))
            }
        }

        let add = try await run(
            executable: "/usr/sbin/lpadmin",
            arguments: [
                "-p", queueName,
                "-E",
                "-v", "socket://\(ip):9100",
                "-P", Self.ppdPath,
                "-o", "printer-is-shared=false"
            ]
        )
        guard add.status == 0 else {
            throw AppError.message(commandError(add, fallback: L10n.t("No se pudo crear la cola de impresión.")))
        }

        _ = try? await run(executable: "/usr/sbin/cupsenable", arguments: [queueName])
        _ = try? await run(executable: "/usr/sbin/cupsaccept", arguments: [queueName])

        if makeDefault {
            // lpadmin -d puede no tener permisos para el destino por defecto
            // del sistema; lpoptions -d lo fija para el usuario actual.
            _ = try? await run(
                executable: "/usr/sbin/lpadmin",
                arguments: ["-d", queueName]
            )
            let userDefault = try await run(
                executable: "/usr/bin/lpoptions",
                arguments: ["-d", queueName]
            )
            guard userDefault.status == 0 else {
                throw AppError.message(commandError(userDefault, fallback: L10n.t("La cola se creó, pero no se pudo marcar como predeterminada.")))
            }
        }
        return queueName
    }

    func printTest(queue: String) async throws {
        let text = [
            "OpenDeskScan",
            L10n.t("Prueba de impresión"),
            L10n.t("Si ves esta página, la cola de impresión funciona correctamente."),
            ""
        ].joined(separator: "\n")
        let output = try await run(
            executable: "/usr/bin/lp",
            arguments: ["-d", queue, "-o", "media=A4", "-t", L10n.t("Prueba OpenDeskScan")],
            stdin: text
        )
        guard output.status == 0 else {
            throw AppError.message(commandError(output, fallback: L10n.t("No se pudo enviar la página de prueba.")))
        }
    }

    private func commandError(_ output: ToolOutput, fallback: String) -> String {
        let stdout = output.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let stderr = output.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        return detail.isEmpty ? fallback : detail
    }

    private func run(executable: String, arguments: [String], stdin: String? = nil) async throws -> ToolOutput {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw AppError.message(L10n.t("No se encontró %@.", URL(fileURLWithPath: executable).lastPathComponent))
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let outputPipe = Pipe()
                let errorPipe = Pipe()
                let inputPipe = Pipe()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.standardOutput = outputPipe
                process.standardError = errorPipe
                process.standardInput = inputPipe
                do {
                    try process.run()
                    if let stdin {
                        try? inputPipe.fileHandleForWriting.write(contentsOf: Data(stdin.utf8))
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
                    continuation.resume(throwing: AppError.message(L10n.t("No se pudo ejecutar %@: %@", executable, error.localizedDescription)))
                }
            }
        }
    }

    private struct ToolOutput {
        var status: Int32
        var stdout: String
        var stderr: String
    }
}
