import Foundation
import PDFKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fail("Uso: hp-merge <pdf-salida> <pagina1.pdf> [pagina2.pdf ...]")
}

let outputURL = URL(fileURLWithPath: args[1])
let inputPaths = Array(args.dropFirst(2))

let merged = PDFDocument()
var pageCount = 0

for path in inputPaths {
    guard let input = PDFDocument(url: URL(fileURLWithPath: path)) else {
        fail("No se pudo abrir \(path)")
    }
    for index in 0..<input.pageCount {
        guard let page = input.page(at: index) else { continue }
        merged.insert(page, at: merged.pageCount)
        pageCount += 1
    }
}

guard pageCount > 0 else {
    fail("No hay páginas para unir")
}

guard merged.write(to: outputURL) else {
    fail("No se pudo escribir \(outputURL.path)")
}

print("MERGED \(pageCount) páginas -> \(outputURL.path)")
