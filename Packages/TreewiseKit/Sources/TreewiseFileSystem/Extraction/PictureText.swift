import CoreGraphics
import Foundation
import TreewiseCore
import Vision
import os

/// The text in the pictures of a PDF's first page, as a sender's logo (ADR 0163): the page
/// drawn as a picture and recognized on the device, without the lines the page's text
/// already holds, so only what the pictures say is left, wherever they stand. Drawing the
/// page, not cutting out each picture, reads a logo made of several pictures as one.
enum PictureText {
    /// The longest side the page is drawn at: a logo's small letters stay readable.
    static let dimension = 2400
    /// The fewest characters a line of the page's own text needs to count as one a picture
    /// repeats, so a lone letter or number leaves the picture's lines alone.
    static let shortestLine = 3
    /// The languages given to the recognizer when it does not tell them itself.
    static let givenLanguages = ["nl-NL", "en-US", "de-DE"]

    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "PictureText")

    /// The lines recognized on `page` as `recognition` says, top to bottom, without those
    /// of `pageLines`, the page's own text; empty when nothing is recognized.
    static func lines(
        of page: CGPDFPage, pageLines: [String],
        recognition: ContentExtractor.Recognition = .accurate
    ) -> [String] {
        guard let picture = ImageRendering.image(of: page, dimension: dimension) else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = recognition == .fast ? .fast : .accurate
        request.usesLanguageCorrection = recognition != .withoutCorrection
        if recognition == .givenLanguages {
            request.automaticallyDetectsLanguage = false
            request.recognitionLanguages = givenLanguages
        }
        do {
            try VNImageRequestHandler(cgImage: picture).perform([request])
        } catch {
            logger.error("Recognizing a page failed: \(error.localizedDescription)")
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
