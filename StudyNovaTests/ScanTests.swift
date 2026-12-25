//
//  ScanTests.swift
//  StudyNovaTests
//
//  PDF creation, page fitting, rotation and file names for the scanner.
//  Sprint 19 (document scanner)
//

import Testing
import UIKit
import PDFKit
@testable import StudyNova

@MainActor
struct ScanTests {
    private func page(_ width: CGFloat, _ height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test func makesOnePdfPagePerScan() throws {
        let result = ScanService.makePDF(from: [page(300, 400), page(400, 300)])
        let pdf = try #require(PDFDocument(data: result.data))
        #expect(pdf.pageCount == 2)
        let wide = try #require(pdf.page(at: 1)).bounds(for: .mediaBox)
        #expect(wide.width > wide.height)
    }

    @Test func rotationSwapsTheSides() {
        #expect(ScanService.rotated(page(300, 400)).size == CGSize(width: 400, height: 300))
    }

    @Test func fitsWithoutStretching() {
        let frame = ScanService.fit(CGSize(width: 100, height: 100), in: CGRect(x: 0, y: 0, width: 200, height: 400))
        #expect(frame == CGRect(x: 0, y: 100, width: 200, height: 200))
    }

    @Test func fileNames() {
        #expect(ScanService.fileName(from: " Week 3/notes ") == "Week 3-notes.pdf")
        #expect(ScanService.fileName(from: "Report.PDF") == "Report.PDF")
        #expect(ScanService.fileName(from: "").hasPrefix("Scan "))
    }
}
