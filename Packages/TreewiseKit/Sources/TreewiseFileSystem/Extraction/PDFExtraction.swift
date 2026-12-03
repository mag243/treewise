import CoreGraphics
import Foundation
import PDFKit
import TreewiseModuleInterface

/// The text and page images of one PDF. Only the text a page holds is read: a scan without
/// a text layer gives none (ADR 0061), but for the pictures of the first page, recognized
/// when asked for, as a sender's logo (ADR 0163).
struct PDFExtraction {
    private let document: PDFDocument
    private let rendering: CGPDFDocument

    /// Opens a PDF; nil when it is damaged or locked with a password.
    init?(url: URL) {
        guard let document = PDFDocument(url: url), !document.isLocked,
            let rendering = CGPDFDocument(url as CFURL)
        else { return nil }
        self.document = document
        self.rendering = rendering
    }

    /// The lines of the first pages, positioned from the top left of their page.
    func textBlocks(maximumPages: Int) -> [PositionedText] {
        (0..<min(document.pageCount, maximumPages)).flatMap { index in
            document.page(at: index).map { lines(of: $0, index: index) } ?? []
        }
    }

    /// PNG pictures of the first pages.
    func pageImages(maximumPages: Int, dimension: Int) -> [Data] {
        (0..<min(document.pageCount, maximumPages)).compactMap { index in
            picture(ofPage: index, dimension: dimension).flatMap(ImageRendering.png)
        }
    }

    /// The lines recognized in the pictures of the first page (ADR 0163).
    func pictureText(_ recognition: ContentExtractor.Recognition) -> [String] {
        guard let first = document.page(at: 0), let drawn = rendering.page(at: 1) else { return [] }
        // Vision measures from the bottom left, the lines from the top left.
        let boxes = lines(of: first, index: 0).map { line in
            CGRect(x: line.x, y: 1 - line.y - line.height, width: line.width, height: line.height)
        }
        return PictureText.lines(of: drawn, textBoxes: boxes, recognition: recognition)
    }

    private func lines(of page: PDFPage, index: Int) -> [PositionedText] {
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0,
            let selections = page.selection(for: bounds)?.selectionsByLine()
        else { return [] }
        return selections.compactMap { line in
            guard let text = line.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                !text.isEmpty
            else { return nil }
            let box = line.bounds(for: page)
            // PDF measures from the bottom left, the interface from the top left.
            return PositionedText(
                text: text, page: index, x: (box.minX - bounds.minX) / bounds.width,
                y: (bounds.maxY - box.maxY) / bounds.height, width: box.width / bounds.width,
                height: box.height / bounds.height)
        }
    }

    private func picture(ofPage index: Int, dimension: Int) -> CGImage? {
        // CGPDFDocument numbers its pages from 1.
        rendering.page(at: index + 1).flatMap { ImageRendering.image(of: $0, dimension: dimension) }
    }
}
