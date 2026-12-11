import Foundation
import AppKit
import PDFKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum PDFService {
    static let fullCrop = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func pageCount(of url: URL) -> Int {
        PDFDocument(url: url)?.pageCount ?? 0
    }

    static func pageSize(of url: URL) -> CGSize? {
        guard let document = PDFDocument(url: url), let page = document.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        return bounds.size
    }

    static func renderPage(at url: URL, dpi: Int) -> CGImage? {
        guard dpi > 0 else { return nil }
        guard let document = PDFDocument(url: url), let page = document.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = CGFloat(dpi) / 72.0
        let width = max(1, Int(round(bounds.width * scale)))
        let height = max(1, Int(round(bounds.height * scale)))
        return render(page: page, bounds: bounds, width: width, height: height, scale: scale)
    }

    static func renderPage(at url: URL, maxPixelWidth: Int) -> CGImage? {
        guard let document = PDFDocument(url: url), let page = document.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = min(CGFloat(maxPixelWidth) / bounds.width, 4.0)
        let width = max(1, Int(round(bounds.width * scale)))
        let height = max(1, Int(round(bounds.height * scale)))
        return render(page: page, bounds: bounds, width: width, height: height, scale: scale)
    }

    private static func render(page: PDFPage, bounds: CGRect, width: Int, height: Int, scale: CGFloat) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.saveGState()
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
        page.draw(with: .mediaBox, to: context)
        context.restoreGState()
        return context.makeImage()
    }

    static func loadImage(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func imagePixelSize(at url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else {
            return nil
        }
        return CGSize(width: width, height: height)
    }

    static func loadImage(at url: URL, maxPixelWidth: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelWidth)
        ]
        if let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return thumbnail
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func previewImage(at url: URL, maxPixelWidth: Int) -> CGImage? {
        if url.pathExtension.lowercased() == "pdf" {
            return renderPage(at: url, maxPixelWidth: maxPixelWidth)
        }
        return loadImage(at: url, maxPixelWidth: maxPixelWidth)
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw AppError.message(L10n.t("No se pudo preparar el PNG de salida."))
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw AppError.message(L10n.t("No se pudo escribir el PNG."))
        }
    }

    static func makePDF(from image: CGImage, dpi: Int, to url: URL) throws {
        let pageWidth = CGFloat(image.width) * 72.0 / CGFloat(max(dpi, 1))
        let pageHeight = CGFloat(image.height) * 72.0 / CGFloat(max(dpi, 1))
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw AppError.message(L10n.t("No se pudo crear el PDF."))
        }
        context.beginPDFPage(nil)
        context.draw(image, in: mediaBox)
        context.endPDFPage()
        context.closePDF()
    }

    static func crop(_ image: CGImage, normalizedRect: CGRect) -> CGImage? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        // CGImage.cropping usa el mismo origen que la vista: arriba-izquierda.
        let rect = CGRect(
            x: normalizedRect.minX * width,
            y: normalizedRect.minY * height,
            width: normalizedRect.width * width,
            height: normalizedRect.height * height
        ).integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard rect.width >= 2, rect.height >= 2 else { return nil }
        return image.cropping(to: rect)
    }

    static func scaled(_ image: CGImage, maxPixelWidth: Int) -> CGImage? {
        guard maxPixelWidth > 0, image.width > maxPixelWidth else { return image }
        let scale = CGFloat(maxPixelWidth) / CGFloat(image.width)
        let width = max(1, Int(round(CGFloat(image.width) * scale)))
        let height = max(1, Int(round(CGFloat(image.height) * scale)))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func rotate(_ image: CGImage, degrees: Int) -> CGImage? {
        let normalized = ((degrees % 360) + 360) % 360
        if normalized == 0 { return image }
        guard normalized == 90 || normalized == 180 || normalized == 270 else { return nil }

        let width = image.width
        let height = image.height
        let newWidth = (normalized == 90 || normalized == 270) ? height : width
        let newHeight = (normalized == 90 || normalized == 270) ? width : height
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: newWidth,
            height: newHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        context.translateBy(x: CGFloat(newWidth) / 2.0, y: CGFloat(newHeight) / 2.0)
        // Grados positivos = sentido horario, igual que los botones de la app.
        context.rotate(by: -CGFloat(normalized) * .pi / 180.0)
        context.translateBy(x: -CGFloat(width) / 2.0, y: -CGFloat(height) / 2.0)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func merge(_ urls: [URL], to outputURL: URL) throws {
        let merged = PDFDocument()
        var count = 0
        for url in urls {
            guard let input = PDFDocument(url: url) else {
                throw AppError.message(L10n.t("No se pudo abrir %@.", url.lastPathComponent))
            }
            for index in 0..<input.pageCount {
                guard let page = input.page(at: index) else { continue }
                merged.insert(page, at: merged.pageCount)
                count += 1
            }
        }
        guard count > 0 else {
            throw AppError.message(L10n.t("No hay páginas para unir."))
        }
        guard merged.write(to: outputURL) else {
            throw AppError.message(L10n.t("No se pudo escribir el PDF final."))
        }
    }
}
