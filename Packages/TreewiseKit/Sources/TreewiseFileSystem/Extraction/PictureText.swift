import CoreGraphics
import Foundation
import TreewiseCore
import Vision
import os

/// The text in the pictures of a PDF's first page, as a sender's logo (ADR 0163): the page
/// drawn as a picture and recognized on the device, without what stands where the page's
/// text is, so only what the pictures say is left, wherever they stand. Drawing the page,
/// not cutting out each picture, reads a logo made of several pictures as one. Where a
/// line stands decides, not its words: a letter often names its sender in a sentence too.
enum PictureText {
    /// The longest side the page is drawn at: a logo's small letters stay readable.
    static let dimension = 2400
    /// The share of a recognized line that the page's text must cover for the line to be
    /// that text, drawn, rather than a picture's.
    static let coveredShare = 0.5
    /// The languages given to the recognizer when it does not tell them itself.
    static let givenLanguages = ["nl-NL", "en-US", "de-DE"]

    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "PictureText")

    /// The lines recognized on `page` as `recognition` says, top to bottom, without those
    /// standing on `textBoxes`, where the page's own text is: fractions of the page, from
    /// its bottom left, as Vision measures. Empty when nothing is recognized.
    static func lines(
        of page: CGPDFPage, textBoxes: [CGRect],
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
        return (request.results ?? [])
            .filter { !isText($0.boundingBox, textBoxes) }
            .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            .compactMap { $0.topCandidates(1).first?.string }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Whether the page's text covers enough of `box` for it to be that text, drawn.
    private static func isText(_ box: CGRect, _ textBoxes: [CGRect]) -> Bool {
        let area = box.width * box.height
        guard area > 0 else { return false }
        let covered = textBoxes.reduce(0) { sum, text in
            let overlap = box.intersection(text)
            return overlap.isNull ? sum : sum + overlap.width * overlap.height
        }
        return covered / area >= coveredShare
    }
}
