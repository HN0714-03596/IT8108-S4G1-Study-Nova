//
//  ScanService.swift
//  StudyNova
//
//  Turns scanned pages into one PDF. Vision reads the text on each page
//  (on the device) and it is added to the PDF as an invisible layer, so the
//  scan can be searched and copied. Runs away from the main thread.
//  Sprint 19 (document scanner)
//

import UIKit
import Vision

nonisolated struct ScanResult: Sendable {
    let data: Data
    let text: String
}

nonisolated enum ScanService {
    /// A4 at 72 points per inch.
    private static let a4 = CGSize(width: 595, height: 842)

    nonisolated struct Line: Sendable {
        let text: String
        /// 0...1, measured from the bottom-left corner (Vision's system).
        let box: CGRect
    }

    static func makePDF(from images: [UIImage]) -> ScanResult {
        let pages = images.map { image in
            let small = prepared(image)
            return (image: small, lines: readText(in: small))
        }

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: a4))
        let data = renderer.pdfData { context in
            for page in pages {
                let isWide = page.image.size.width > page.image.size.height
                let bounds = CGRect(origin: .zero, size: isWide ? CGSize(width: a4.height, height: a4.width) : a4)
                context.beginPage(withBounds: bounds, pageInfo: [:])
                let frame = fit(page.image.size, in: bounds)
                page.image.draw(in: frame)
                for line in page.lines { drawInvisible(line, in: frame) }
            }
        }
        let text = pages.map { page in page.lines.map(\.text).joined(separator: "\n") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        return ScanResult(data: data, text: text)
    }

    static func rotated(_ image: UIImage) -> UIImage {
        let size = CGSize(width: image.size.height, height: image.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            context.cgContext.rotate(by: .pi / 2)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
    }

    /// "Week 3: notes/draft" -> "Week 3- notes-draft.pdf"
    static func fileName(from name: String, date: Date = Date()) -> String {
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|#%"))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Scan " + date.formatted(.iso8601.year().month().day()) : String(cleaned.prefix(80))
        return base.lowercased().hasSuffix(".pdf") ? base : base + ".pdf"
    }

    /// Centres the page image without stretching it.
    static func fit(_ size: CGSize, in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: bounds.midX - fitted.width / 2, y: bounds.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
    }

    // MARK: Steps

    /// Upright, at most 2000 pixels on the long side, and JPEG-compressed,
    /// so a scan of many pages stays well under the 25 MB upload limit.
    private static func prepared(_ image: UIImage) -> UIImage {
        let pixels = max(image.size.width, image.size.height) * image.scale
        let ratio = min(1, 2000 / max(pixels, 1)) * image.scale
        let size = CGSize(width: max(1, image.size.width * ratio), height: max(1, image.size.height * ratio))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return upright.jpegData(compressionQuality: 0.7).flatMap(UIImage.init(data:)) ?? upright
    }

    /// A page with no readable text simply has no lines.
    private static func readText(in image: UIImage) -> [Line] {
        guard let cgImage = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: cgImage).perform([request])
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map { Line(text: $0.string, box: observation.boundingBox) }
        }
    }

    private static func drawInvisible(_ line: Line, in frame: CGRect) {
        let rect = CGRect(x: frame.minX + line.box.minX * frame.width,
                          y: frame.minY + (1 - line.box.maxY) * frame.height,
                          width: line.box.width * frame.width, height: line.box.height * frame.height)
        // Pick the font size that makes the hidden text as wide as the printed text.
        let measured = (line.text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 10)]).width
        guard measured > 0, rect.width > 0 else { return }
        let font = UIFont.systemFont(ofSize: max(1, 10 * rect.width / measured))
        (line.text as NSString).draw(at: rect.origin, withAttributes: [.font: font, .foregroundColor: UIColor.clear])
    }
}
