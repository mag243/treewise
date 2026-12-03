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
    /// The most bytes read of a plain text file. UTF-8 takes up to four per character.
    private static let maximumPlainTextBytes = maximumTextLength * 4

    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "ContentExtractor")

    /// Creates an extractor.
    public init() {}

    /// Returns the content of the given kinds from the file at `url`: of a PDF its first
    /// `pages`, at most `maximumPages`. An image file, and a page without
    /// text, give no text: Treewise recognizes none (ADR 0061), but for the pictures at
    /// the top of a PDF's first page when `kinds` asks for them (ADR 0163).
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
            headerPictureText: kinds.contains(.headerPictureText) ? pdf.headerPictureText() : nil)
    }

    private func content(
        blocks: [PositionedText], kinds: Set<ModuleContentKind>, images: [Data]?,
        headerPictureText: [String]?
    ) -> ModuleContent {
        let limited = limit(blocks)
        return ModuleContent(
            text: kinds.contains(.text) && !limited.isEmpty
                ? limited.map(\.text).joined(separator: "\n") : nil,
            positionedText: kinds.contains(.positionedText) && !limited.isEmpty ? limited : nil,
            pageImages: images, headerPictureText: headerPictureText)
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
