import Foundation
import CoreGraphics
import AppKit
import Vision

/// Analiza un escaneo completo del cristal y propone varias áreas.
///
/// La detección es deliberadamente conservadora: combina rectángulos de
/// Vision (bordes de papel) con componentes de tinta conectados. Si no hay
/// una propuesta clara, devuelve una sola área o ninguna y la app ofrece
/// dividir a mano.
struct ScanSplitAnalysis {
    let image: CGImage
    let width: Int
    let height: Int

    private let foreground: [UInt8]
    private let integral: [Int32]
    private let dilated: [UInt8]
    private let integralWidth: Int

    init?(image source: CGImage) {
        let maxDimension: CGFloat = 1500
        let sourceWidth = CGFloat(source.width)
        let sourceHeight = CGFloat(source.height)
        guard sourceWidth > 20, sourceHeight > 20 else { return nil }

        let scale = min(1, maxDimension / max(sourceWidth, sourceHeight))
        let targetWidth = max(1, Int(round(sourceWidth * scale)))
        let targetHeight = max(1, Int(round(sourceHeight * scale)))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: targetWidth * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))

        guard let data = context.data,
              let image = context.makeImage() else { return nil }

        let pointer = data.bindMemory(to: UInt8.self, capacity: targetWidth * targetHeight * 4)
        let pixelCount = targetWidth * targetHeight

        // Fondo: banda del borde. En un escaneo normal es el blanco del cristal.
        let band = max(2, min(targetWidth, targetHeight) / 60)
        var bgR = 0, bgG = 0, bgB = 0, bgCount = 0
        let step = max(1, min(targetWidth, targetHeight) / 500)
        func sample(_ x: Int, _ y: Int) {
            let offset = (y * targetWidth + x) * 4
            bgR += Int(pointer[offset])
            bgG += Int(pointer[offset + 1])
            bgB += Int(pointer[offset + 2])
            bgCount += 1
        }
        for y in stride(from: 0, to: min(band, targetHeight), by: step) {
            for x in stride(from: 0, to: targetWidth, by: step) { sample(x, y) }
        }
        for y in stride(from: max(0, targetHeight - band), to: targetHeight, by: step) {
            for x in stride(from: 0, to: targetWidth, by: step) { sample(x, y) }
        }
        for x in stride(from: 0, to: min(band, targetWidth), by: step) {
            for y in stride(from: 0, to: targetHeight, by: step) { sample(x, y) }
        }
        for x in stride(from: max(0, targetWidth - band), to: targetWidth, by: step) {
            for y in stride(from: 0, to: targetHeight, by: step) { sample(x, y) }
        }
        let background = bgCount > 0
            ? (bgR / bgCount, bgG / bgCount, bgB / bgCount)
            : (255, 255, 255)

        var mask = [UInt8](repeating: 0, count: pixelCount)
        var foregroundCount = 0
        for y in 0..<targetHeight {
            for x in 0..<targetWidth {
                let offset = (y * targetWidth + x) * 4
                let r = Int(pointer[offset])
                let g = Int(pointer[offset + 1])
                let b = Int(pointer[offset + 2])
                let brightness = (r + g + b) / 3
                let difference = max(
                    abs(r - background.0),
                    abs(g - background.1),
                    abs(b - background.2)
                )
                if brightness < 200 || difference > 10 {
                    mask[y * targetWidth + x] = 1
                    foregroundCount += 1
                }
            }
        }

        // Si casi todo es "tinta", el umbral no sirve (foto oscura o fondo
        // distinto). En ese caso se usa un umbral relativo a la media.
        if Double(foregroundCount) / Double(pixelCount) > 0.55 {
            var sum = 0
            for index in stride(from: 0, to: pixelCount * 4, by: 4) {
                sum += (Int(pointer[index]) + Int(pointer[index + 1]) + Int(pointer[index + 2])) / 3
            }
            let mean = sum / max(1, pixelCount)
            let threshold = max(60, mean - 28)
            foregroundCount = 0
            for y in 0..<targetHeight {
                for x in 0..<targetWidth {
                    let offset = (y * targetWidth + x) * 4
                    let brightness = (
                        Int(pointer[offset]) + Int(pointer[offset + 1]) + Int(pointer[offset + 2])
                    ) / 3
                    if brightness < threshold {
                        mask[y * targetWidth + x] = 1
                        foregroundCount += 1
                    } else {
                        mask[y * targetWidth + x] = 0
                    }
                }
            }
        }

        // Integral de la máscara para consultas rápidas por ventana.
        let iw = targetWidth + 1
        var integral = [Int32](repeating: 0, count: iw * (targetHeight + 1))
        for y in 0..<targetHeight {
            var rowSum: Int32 = 0
            for x in 0..<targetWidth {
                rowSum += Int32(mask[y * targetWidth + x])
                integral[(y + 1) * iw + (x + 1)] = integral[y * iw + (x + 1)] + rowSum
            }
        }

        // Dilatación: conecta palabras y líneas dentro de un mismo documento,
        // pero no documentos separados por un hueco grande.
        let radius = max(6, Int(Double(min(targetWidth, targetHeight)) * 0.020))
        var dilated = [UInt8](repeating: 0, count: pixelCount)
        func boxSum(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Int32 {
            let ax = max(0, min(x0, targetWidth))
            let ay = max(0, min(y0, targetHeight))
            let bx = max(0, min(x1, targetWidth))
            let by = max(0, min(y1, targetHeight))
            return integral[by * iw + bx]
                - integral[ay * iw + bx]
                - integral[by * iw + ax]
                + integral[ay * iw + ax]
        }
        for y in 0..<targetHeight {
            let y0 = max(0, y - radius)
            let y1 = min(targetHeight, y + radius + 1)
            for x in 0..<targetWidth {
                if mask[y * targetWidth + x] == 1 {
                    dilated[y * targetWidth + x] = 1
                    continue
                }
                let x0 = max(0, x - radius)
                let x1 = min(targetWidth, x + radius + 1)
                if boxSum(x0, y0, x1, y1) > 0 {
                    dilated[y * targetWidth + x] = 1
                }
            }
        }

        self.image = image
        self.width = targetWidth
        self.height = targetHeight
        self.foreground = mask
        self.integral = integral
        self.dilated = dilated
        self.integralWidth = iw
    }

    // MARK: - Propuesta de áreas

    func proposedRegions() -> [CGRect] {
        let vision = visionRegions()
        let ink = inkRegions()

        // La tinta separa mejor varios documentos en el cristal claro del
        // escáner. Vision ayuda cuando el fondo es oscuro o los papeles no
        // tienen tinta suficiente para formar componentes separados.
        let chosen: [CGRect]
        if ink.count >= 2 {
            chosen = ink
        } else if vision.count >= 2 {
            chosen = vision
        } else if vision.count == 1 {
            chosen = vision
        } else {
            chosen = ink
        }

        var result = chosen
            .map { expanded($0, by: 0.008) }
            .filter { area($0) >= 0.008 }

        if result.count > 10 {
            result = Array(result.sorted { area($0) > area($1) }.prefix(10))
        }
        return Self.readingOrder(result)
    }

    /// Caja del contenido visible. Se usa para dividir a mano cuando no hay
    /// varias áreas detectadas.
    func contentBounds() -> CGRect? {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            for x in 0..<width where foreground[y * width + x] == 1 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let rect = CGRect(
            x: CGFloat(minX) / CGFloat(width),
            y: CGFloat(minY) / CGFloat(height),
            width: CGFloat(maxX - minX + 1) / CGFloat(width),
            height: CGFloat(maxY - minY + 1) / CGFloat(height)
        )
        return expanded(rect, by: 0.006)
    }

    /// Punto de corte dentro de `rect`, buscando el pasillo blanco más ancho.
    /// Devuelve la coordenada normalizada del corte.
    func bestSplit(in rect: CGRect, axis: SplitAxis) -> CGFloat {
        let clipped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard clipped.width > 0.02, clipped.height > 0.02 else {
            return axis == .vertical ? rect.midX : rect.midY
        }

        let x0 = max(0, min(width, Int(round(clipped.minX * CGFloat(width)))))
        let x1 = max(x0 + 1, min(width, Int(round(clipped.maxX * CGFloat(width)))))
        let y0 = max(0, min(height, Int(round(clipped.minY * CGFloat(height)))))
        let y1 = max(y0 + 1, min(height, Int(round(clipped.maxY * CGFloat(height)))))

        let minimumRun = max(6, Int(Double(axis == .vertical ? x1 - x0 : y1 - y0) * 0.02))
        var bestStart = -1
        var bestEnd = -1
        var runStart = -1

        func finishRun(_ end: Int) {
            guard runStart >= 0 else { return }
            let length = end - runStart
            if length > bestEnd - bestStart {
                bestStart = runStart
                bestEnd = end
            }
            runStart = -1
        }

        if axis == .vertical {
            let limit = max(1, Int(Double(y1 - y0) * 0.01))
            for x in x0..<x1 {
                let count = countForeground(x0: x, y0: y0, x1: x + 1, y1: y1)
                if count <= limit {
                    if runStart < 0 { runStart = x }
                } else {
                    finishRun(x)
                }
            }
            finishRun(x1)
        } else {
            let limit = max(1, Int(Double(x1 - x0) * 0.01))
            for y in y0..<y1 {
                let count = countForeground(x0: x0, y0: y, x1: x1, y1: y + 1)
                if count <= limit {
                    if runStart < 0 { runStart = y }
                } else {
                    finishRun(y)
                }
            }
            finishRun(y1)
        }

        let midpoint = axis == .vertical ? clipped.midX : clipped.midY
        guard bestStart >= 0, bestEnd - bestStart >= minimumRun else {
            return midpoint
        }
        let center = CGFloat(bestStart + bestEnd) / 2
        return axis == .vertical ? center / CGFloat(width) : center / CGFloat(height)
    }

    /// Ajusta un área al contenido real con un pequeño margen.
    func tightened(_ rect: CGRect) -> CGRect {
        let clipped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard clipped.width > 0.01, clipped.height > 0.01 else { return rect }
        let x0 = max(0, min(width - 1, Int(round(clipped.minX * CGFloat(width)))))
        let x1 = max(x0 + 1, min(width, Int(round(clipped.maxX * CGFloat(width)))))
        let y0 = max(0, min(height - 1, Int(round(clipped.minY * CGFloat(height)))))
        let y1 = max(y0 + 1, min(height, Int(round(clipped.maxY * CGFloat(height)))))

        var minX = x1, minY = y1, maxX = x0, maxY = y0
        for y in y0..<y1 {
            for x in x0..<x1 where foreground[y * width + x] == 1 {
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return rect }
        let content = CGRect(
            x: CGFloat(minX) / CGFloat(width),
            y: CGFloat(minY) / CGFloat(height),
            width: CGFloat(maxX - minX + 1) / CGFloat(width),
            height: CGFloat(maxY - minY + 1) / CGFloat(height)
        )
        return expanded(content, by: 0.01)
    }

    // MARK: - Componentes de tinta

    private func inkRegions() -> [CGRect] {
        let pixelCount = width * height
        var visited = [Bool](repeating: false, count: pixelCount)
        var boxes: [CGRect] = []
        var stack: [Int] = []
        stack.reserveCapacity(2048)

        for start in 0..<pixelCount where dilated[start] == 1 && !visited[start] {
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            visited[start] = true
            var minX = width, minY = height, maxX = 0, maxY = 0
            var pixels = 0

            while let index = stack.popLast() {
                let x = index % width
                let y = index / width
                pixels += 1
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }

                if x > 0 {
                    let next = index - 1
                    if dilated[next] == 1 && !visited[next] {
                        visited[next] = true
                        stack.append(next)
                    }
                }
                if x + 1 < width {
                    let next = index + 1
                    if dilated[next] == 1 && !visited[next] {
                        visited[next] = true
                        stack.append(next)
                    }
                }
                if y > 0 {
                    let next = index - width
                    if dilated[next] == 1 && !visited[next] {
                        visited[next] = true
                        stack.append(next)
                    }
                }
                if y + 1 < height {
                    let next = index + width
                    if dilated[next] == 1 && !visited[next] {
                        visited[next] = true
                        stack.append(next)
                    }
                }
            }

            guard pixels >= 24 else { continue }
            let box = CGRect(
                x: CGFloat(minX) / CGFloat(width),
                y: CGFloat(minY) / CGFloat(height),
                width: CGFloat(maxX - minX + 1) / CGFloat(width),
                height: CGFloat(maxY - minY + 1) / CGFloat(height)
            )
            guard area(box) >= 0.012,
                  box.width >= 0.04,
                  box.height >= 0.04,
                  box.width / max(box.height, 0.001) >= 0.08,
                  box.width / max(box.height, 0.001) <= 12 else { continue }
            boxes.append(box)
        }

        return merged(boxes)
    }

    // MARK: - Rectángulos de Vision

    private func visionRegions() -> [CGRect] {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 16
        request.minimumConfidence = 0.30
        request.minimumSize = 0.05
        request.minimumAspectRatio = 0.08
        request.maximumAspectRatio = 12
        request.quadratureTolerance = 45

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil else { return [] }

        var boxes: [CGRect] = []
        for observation in request.results ?? [] {
            guard observation.confidence >= 0.30 else { continue }
            let box = observation.boundingBox
            let rect = CGRect(
                x: box.minX,
                y: 1 - box.maxY,
                width: box.width,
                height: box.height
            )
            guard area(rect) >= 0.012,
                  area(rect) <= 0.96,
                  rect.width >= 0.04,
                  rect.height >= 0.04,
                  rect.width / max(rect.height, 0.001) >= 0.08,
                  rect.width / max(rect.height, 0.001) <= 12 else { continue }
            boxes.append(rect)
        }
        return merged(boxes)
    }

    // MARK: - Utilidades

    private func countForeground(x0: Int, y0: Int, x1: Int, y1: Int) -> Int {
        let ax = max(0, min(x0, width))
        let ay = max(0, min(y0, height))
        let bx = max(0, min(x1, width))
        let by = max(0, min(y1, height))
        let sum = integral[by * integralWidth + bx]
            - integral[ay * integralWidth + bx]
            - integral[by * integralWidth + ax]
            + integral[ay * integralWidth + ax]
        return Int(sum)
    }

    private func merged(_ boxes: [CGRect]) -> [CGRect] {
        var result: [CGRect] = []
        for box in boxes.sorted(by: { area($0) > area($1) }) {
            if let index = result.firstIndex(where: {
                intersectionOverUnion($0, box) > 0.55 || $0.contains(box) || box.contains($0)
            }) {
                result[index] = result[index].union(box)
            } else {
                result.append(box)
            }
        }
        return mergeVerticalBands(result)
    }

    /// Une bandas de texto de una misma página (párrafos, secciones) sin
    /// unir dos hojas colocadas una al lado de la otra. El hueco vertical
    /// debe ser pequeño y el ancho de ambas cajas casi el mismo.
    private func mergeVerticalBands(_ boxes: [CGRect]) -> [CGRect] {
        var result = boxes.sorted { $0.minY < $1.minY }
        var changed = true
        while changed {
            changed = false
            outer: for first in result.indices {
                for second in result.indices where second > first {
                    let a = result[first]
                    let b = result[second]
                    let overlapX = max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX))
                    let minWidth = min(a.width, b.width)
                    let verticalGap = max(0, max(a.minY, b.minY) - min(a.maxY, b.maxY))
                    guard minWidth > 0,
                          overlapX / minWidth >= 0.78,
                          verticalGap < 0.05 else { continue }
                    result[first] = a.union(b)
                    result.remove(at: second)
                    changed = true
                    break outer
                }
            }
        }
        return result
    }

    private func expanded(_ rect: CGRect, by amount: CGFloat) -> CGRect {
        rect.insetBy(dx: -amount, dy: -amount)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    private func area(_ rect: CGRect) -> CGFloat {
        max(0, rect.width) * max(0, rect.height)
    }

    private func intersectionOverUnion(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        guard !intersection.isNull else { return 0 }
        let interArea = area(intersection)
        let unionArea = area(a) + area(b) - interArea
        return unionArea > 0 ? interArea / unionArea : 0
    }

    /// Orden de lectura: filas de arriba abajo y, dentro de cada fila,
    /// de izquierda a derecha.
    static func readingOrder(_ rects: [CGRect]) -> [CGRect] {
        guard !rects.isEmpty else { return [] }
        let sorted = rects.sorted { $0.minY < $1.minY }
        var rows: [[CGRect]] = []

        for rect in sorted {
            if var row = rows.last {
                let rowTop = row.map(\.minY).min() ?? rect.minY
                let rowBottom = row.map(\.maxY).max() ?? rect.maxY
                let overlap = min(rowBottom, rect.maxY) - max(rowTop, rect.minY)
                let minHeight = min(row.map(\.height).min() ?? rect.height, rect.height)
                if overlap > minHeight * 0.3 {
                    row.append(rect)
                    rows[rows.count - 1] = row
                    continue
                }
            }
            rows.append([rect])
        }

        return rows.flatMap { $0.sorted { $0.minX < $1.minX } }
    }
}

enum SplitAxis {
    case vertical
    case horizontal
}
