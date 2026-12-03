import CoreGraphics
import Foundation
import TreewiseCore
import Vision
import os

/// The text in the pictures at the top of a PDF's first page, as a sender's logo (ADR 0163):
/// the top of the page drawn as a picture and recognized on the device, without the lines
/// the page's text already holds, so only what the pictures say is left. Drawing the top of
/// the page, not cutting out each picture, reads a logo made of several pictures as one.
enum HeaderPictureText {
    /// The part of the first page read, from its top.
    static let topShare: CGFloat = 0.25
    /// The longest side the page is drawn at: a logo's small letters stay readable.
    static let dimension = 2400
    /// The fewest characters a line of the page's own text needs to count as one a picture
    /// repeats, so a lone letter or number leaves the picture's lines alone.
    static let shortestLine = 3

    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "HeaderPictureText")

    /// The lines recognized at the top of `page`, top to bottom, without those of
    /// `pageLines`, the page's own text; empty when nothing is recognized.
    static func lines(of page: CGPDFPage, pageLines: [String]) -> [String] {
        guard let picture = ImageRendering.image(of: page, dimension: dimension) else { return [] }
        let height = Int((CGFloat(picture.height) * topShare).rounded())
        guard height > 0,
            let top = picture.cropping(to: CGRect(x: 0, y: 0, width: picture.width, height: height))
        else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        do {
            try VNImageRequestHandler(cgImage: top).perform([request])
        } catch {
            logger.error("Recognizing a page's top failed: \(error.localizedDescription)")
            return []
        }
        let own = pageLines.map(normalized).filter { $0.count >= shortestLine }
        return (request.results ?? [])
            .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            .compactMap { $0.topCandidates(1).first?.string }
            .filter { line in
                let text = normalized(line)
                return !text.isEmpty && !own.contains { $0.contains(text) || text.contains($0) }
            }
    }

    /// Lower case, single spaces: a line as the page and the picture both give it.
    private static func normalized(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
