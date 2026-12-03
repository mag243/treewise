import CoreGraphics
import CoreText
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
        return recognized(in: picture, recognition: recognition)
            .filter { !isText($0.boundingBox, textBoxes) }
            .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            .compactMap { $0.topCandidates(1).first?.string }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// The word drawn to warm the recognition.
    static let warmingWord = "TREEWISE"
    /// The size of the picture the word is drawn in, and of its letters.
    private static let warmingSize = CGSize(width: 480, height: 120)
    private static let warmingFontSize: CGFloat = 64
    /// A recognition slower than this is logged: it loaded the model (ADR 0163).
    private static let slowRecognition: TimeInterval = 2

    /// Recognizes a drawn word as `lines(of:textBoxes:recognition:)` recognizes a page, so
    /// Vision loads its model before a page needs it (ADR 0163); a blank picture might
    /// leave it unloaded. Returns the lines read, the word itself when all went well.
    static func warm(_ recognition: ContentExtractor.Recognition) -> [String] {
        guard let picture = wordPicture() else { return [] }
        let started = Date()
        let lines = recognized(in: picture, recognition: recognition)
            .compactMap { $0.topCandidates(1).first?.string }
        let seconds = Date().timeIntervalSince(started)
        logger.notice("Warming the recognition took \(seconds, format: .fixed(precision: 2)) s")
        return lines
    }

    /// What Vision recognizes in `picture` as `recognition` says; none when it fails.
    private static func recognized(
        in picture: CGImage, recognition: ContentExtractor.Recognition
    ) -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = recognition == .fast ? .fast : .accurate
        request.usesLanguageCorrection = recognition != .withoutCorrection
        if recognition == .givenLanguages {
            request.automaticallyDetectsLanguage = false
            request.recognitionLanguages = givenLanguages
        }
        let started = Date()
        do {
            try VNImageRequestHandler(cgImage: picture).perform([request])
        } catch {
            logger.error("Recognizing a picture failed: \(error.localizedDescription)")
            return []
        }
        let seconds = Date().timeIntervalSince(started)
        if seconds > slowRecognition {
            logger.notice("Recognizing a picture took \(seconds, format: .fixed(precision: 1)) s")
        }
        return request.results ?? []
    }

    private static func wordPicture() -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: Int(warmingSize.width), height: Int(warmingSize.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: warmingSize))
        let font = CTFontCreateWithName("Helvetica" as CFString, warmingFontSize, nil)
        let word = NSAttributedString(
            string: warmingWord,
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String):
                    CGColor(gray: 0, alpha: 1),
            ])
        context.textPosition = CGPoint(x: warmingFontSize / 2, y: warmingFontSize / 2)
        CTLineDraw(CTLineCreateWithAttributedString(word), context)
        return context.makeImage()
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
