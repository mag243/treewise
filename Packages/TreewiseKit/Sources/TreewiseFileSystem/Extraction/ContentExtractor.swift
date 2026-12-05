import Foundation
import TreewiseCore
import TreewiseModuleInterface
import UniformTypeIdentifiers
import os

/// Reads what a module may see of a file the user chose, on the device (ADR 0057).
/// It reads one file per call and never walks a folder. What it cannot read gives
/// an empty result and no error, because a module can still work from names.
///
/// Reading a PDF takes time: call it away from the main actor.
public struct ContentExtractor: Sendable {
    /// The most characters of text a module receives from one file.
    public static let maximumTextLength = 200_000
    /// The most pages of a PDF a module may declare; it gets the first one unless it
    /// declares more (ADR 0061).
    public static let maximumPages = 3
    /// The longest side of an image a module receives, in pixels.
    public static let maximumImageDimension = 1600
    /// The most documents read at once: half the Mac's cores, at least 2 and at most 4, so
    /// a folder is read fast without the fans and the battery noticing (ADR 0073, amended
    /// 2026-12-05).
    public static let documentsAtOnce = documentsAtOnce(
        cores: ProcessInfo.processInfo.activeProcessorCount)
    /// The fewest documents read at once, on a Mac with few cores.
    static let minimumDocumentsAtOnce = 2
    /// The most: each takes about a core and a fifth, as PDFKit uses threads of its own, and
    /// beyond 4 the time gained is small for the load (measured 2026-12-05).
    static let maximumDocumentsAtOnce = 4

    /// How many documents a Mac with `cores` reads at once.
    public static func documentsAtOnce(cores: Int) -> Int {
        min(maximumDocumentsAtOnce, max(minimumDocumentsAtOnce, cores / 2))
    }

    /// The most bytes read of a plain text file. UTF-8 takes up to four per character.
    private static let maximumPlainTextBytes = maximumTextLength * 4

    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "ContentExtractor")

    /// How the text in a page's pictures is recognized (ADR 0163): Vision's accurate way,
    /// the default, or one that may start or run faster, for the measurement to compare.
    public enum Recognition: String, CaseIterable, Sendable {
        /// Accurate, with language correction and the languages told by Vision.
        case accurate
        /// Accurate, without language correction.
        case withoutCorrection
        /// Accurate, with Dutch, English and German given rather than told.
        case givenLanguages
        /// Vision's fast way.
        case fast
    }

    private let recognition: Recognition

    /// Creates an extractor that recognizes pictures' text as `recognition` says.
    public init(recognition: Recognition = .accurate) {
        self.recognition = recognition
    }

    /// Returns the content of the given kinds from the file at `url`: of a PDF its first
    /// `pages`, at most `maximumPages`. An image file, and a page without
    /// text, give no text: Treewise recognizes none (ADR 0061), but for the pictures of
    /// a PDF's first page when `kinds` asks for them (ADR 0163).
    ///
    /// Postcondition: the result holds only `kinds`, within this type's limits.
    public func content(of url: URL, kinds: Set<ModuleContentKind>, pages: Int = 1)
        -> ModuleContent
    {
        guard !kinds.isEmpty,
            let values = try? url.resourceValues(forKeys: [.contentTypeKey, .isRegularFileKey]),
            values.isRegularFile == true, let type = values.contentType
        else { return ModuleContent() }
        if type.conforms(to: .pdf) {
            return pdfContent(of: url, kinds: kinds, pages: min(max(pages, 1), Self.maximumPages))
        }
        if type.conforms(to: .text), kinds.contains(.text) {
            return ModuleContent(text: plainText(of: url))
        }
        return ModuleContent()
    }

    /// Loads the model that recognizes pictures' text, by recognizing a drawn word, so the
    /// first logo read does not wait for it (ADR 0163). It blocks while the model loads,
    /// which can take many seconds once: call it on a background queue. Returns the lines
    /// read, the word when all went well.
    @discardableResult
    public func warmRecognition() -> [String] {
        PictureText.warm(recognition)
    }

    private func plainText(of url: URL) -> String? {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: Self.maximumPlainTextBytes) ?? Data()
            // swiftlint:disable:next optional_data_string_conversion - a file may hold invalid bytes, and the read may cut a character
            let text = String(decoding: data, as: UTF8.self)
            return String(text.prefix(Self.maximumTextLength))
        } catch {
            Self.logger.error("Reading text failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func pdfContent(of url: URL, kinds: Set<ModuleContentKind>, pages: Int)
        -> ModuleContent
    {
        guard let pdf = PDFExtraction(url: url) else { return ModuleContent() }
        let wantsText = !kinds.isDisjoint(with: [.text, .positionedText])
        return content(
            blocks: wantsText ? pdf.textBlocks(maximumPages: pages) : [], kinds: kinds,
            images: kinds.contains(.pageImages)
                ? pdf.pageImages(maximumPages: pages, dimension: Self.maximumImageDimension)
                : nil,
            pictureText: kinds.contains(.pictureText) ? pdf.pictureText(recognition) : nil)
    }

    private func content(
        blocks: [PositionedText], kinds: Set<ModuleContentKind>, images: [Data]?,
        pictureText: [String]?
    ) -> ModuleContent {
        let limited = limit(blocks)
        return ModuleContent(
            text: kinds.contains(.text) && !limited.isEmpty
                ? limited.map(\.text).joined(separator: "\n") : nil,
            positionedText: kinds.contains(.positionedText) && !limited.isEmpty ? limited : nil,
            pageImages: images, pictureText: pictureText)
    }

    /// Keeps the blocks that fit within the text limit, counting the line breaks
    /// they are joined with.
    private func limit(_ blocks: [PositionedText]) -> [PositionedText] {
        var remaining = Self.maximumTextLength
        var result: [PositionedText] = []
        for block in blocks {
            remaining -= block.text.count + 1
            guard remaining >= 0 else { break }
            result.append(block)
        }
        return result
    }
}
