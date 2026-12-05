import CoreGraphics
import Foundation
import ImageIO
import Testing
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

/// What Treewise hands a module from a chosen file (ADR 0057).
@Suite struct ContentExtractorTests {
    private let folder: TempDirectory
    private let extractor = ContentExtractor()

    init() throws {
        folder = try TempDirectory()
    }

    private func pdf(_ pages: [[String]]) throws -> URL {
        let url = folder.url("doc.pdf")
        try ContentFixtures.writePDF(pages: pages, to: url)
        return url
    }

    /// Half the cores, at least 2 and at most 4 (ADR 0073, amended 2026-12-05).
    @Test(arguments: [(cores: 1, documents: 2), (3, 2), (6, 3), (8, 4), (14, 4), (24, 4)])
    func readsHalfTheCoresWorthOfDocumentsAtOnce(cores: Int, documents: Int) {
        #expect(ContentExtractor.documentsAtOnce(cores: cores) == documents)
    }

    @Test func givesNothingWhenNothingIsDeclared() throws {
        let content = extractor.content(of: try pdf([["Invoice"]]), kinds: [])
        #expect(content == ModuleContent())
    }

    @Test func givesOnlyWhatIsDeclared() throws {
        let content = extractor.content(of: try pdf([["Invoice"]]), kinds: [.text])
        #expect(content.text?.contains("Invoice") == true)
        #expect(content.positionedText == nil)
        #expect(content.pageImages == nil)
    }

    @Test func readsAPlainTextFile() throws {
        let url = folder.url("notes.txt")
        try Data("Dear customer".utf8).write(to: url)
        #expect(extractor.content(of: url, kinds: [.text]).text == "Dear customer")
    }

    @Test func limitsAPlainTextFile() throws {
        let url = folder.url("long.txt")
        let long = String(repeating: "a", count: ContentExtractor.maximumTextLength + 10)
        try Data(long.utf8).write(to: url)
        #expect(
            extractor.content(of: url, kinds: [.text]).text?.count
                == ContentExtractor.maximumTextLength)
    }

    @Test func survivesInvalidUTF8() throws {
        let url = folder.url("broken.txt")
        try Data([0x41, 0xFF, 0x42]).write(to: url)
        #expect(extractor.content(of: url, kinds: [.text]).text?.hasPrefix("A") == true)
    }

    /// The first page of a PDF, unless a module declares more (ADR 0061).
    @Test func readsTheFirstPageOfAPDF() throws {
        let text = extractor.content(of: try pdf([["First"], ["Second"]]), kinds: [.text]).text
        #expect(text?.contains("First") == true)
        #expect(text?.contains("Second") == false)
    }

    @Test func readsThePagesAModuleDeclares() throws {
        let pages = [["First"], ["Second"], ["Third"]]
        let text = extractor.content(of: try pdf(pages), kinds: [.text], pages: 2).text
        #expect(text?.contains("Second") == true)
        #expect(text?.contains("Third") == false)
    }

    @Test func readsNoMorePagesThanItsLimitWhateverIsDeclared() throws {
        let pages = (0...ContentExtractor.maximumPages).map { ["Page\($0)x"] }
        let text = extractor.content(
            of: try pdf(pages), kinds: [.text], pages: ContentExtractor.maximumPages + 5
        ).text
        #expect(text?.contains("Page\(ContentExtractor.maximumPages - 1)x") == true)
        #expect(text?.contains("Page\(ContentExtractor.maximumPages)x") == false)
    }

    @Test func givesPositionsMeasuredFromTheTopOfThePage() throws {
        let blocks = try #require(
            extractor.content(of: try pdf([["Top", "Below"]]), kinds: [.positionedText])
                .positionedText)
        let top = try #require(blocks.first { $0.text.contains("Top") })
        let below = try #require(blocks.first { $0.text.contains("Below") })
        #expect(top.page == 0)
        #expect(top.y < below.y)
        #expect((0...1).contains(top.x))
        #expect(top.width > 0 && top.height > 0)
    }

    @Test func numbersThePagesOfPositionedText() throws {
        let blocks = extractor.content(
            of: try pdf([["One"], ["Two"]]), kinds: [.positionedText], pages: 2
        ).positionedText
        #expect(blocks?.first { $0.text.contains("Two") }?.page == 1)
    }

    @Test func rendersPagesAsPNG() throws {
        let images = extractor.content(
            of: try pdf([["One"], ["Two"]]), kinds: [.pageImages], pages: 2
        ).pageImages
        #expect(images?.count == 2)
        #expect(images?.first.map(isPNG) == true)
    }

    @Test func limitsTheSizeOfARenderedPage() throws {
        let image = try #require(
            extractor.content(of: try pdf([["One"]]), kinds: [.pageImages]).pageImages?.first)
        let source = try #require(CGImageSourceCreateWithData(image as CFData, nil))
        let picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(max(picture.width, picture.height) <= ContentExtractor.maximumImageDimension)
    }

    /// A picture is made of the pages a module gets (ADR 0061).
    @Test func picturesThePagesItReads() throws {
        let pages = (0...ContentExtractor.maximumPages).map { ["\($0)"] }
        let url = try pdf(pages)
        #expect(extractor.content(of: url, kinds: [.pageImages]).pageImages?.count == 1)
        let declared = extractor.content(
            of: url, kinds: [.pageImages], pages: ContentExtractor.maximumPages + 5)
        #expect(declared.pageImages?.count == ContentExtractor.maximumPages)
    }

    /// An image file gives no recognised text and no picture of itself (ADR 0061).
    @Test func givesNothingOfAnImage() throws {
        let url = folder.url("photo.png")
        try ContentFixtures.writePNG(lines: ["Invoice 4711"], to: url)
        let all = Set(ModuleContentKind.allCases)
        #expect(extractor.content(of: url, kinds: all) == ModuleContent())
    }

    @Test func givesNothingFromADamagedPDF() throws {
        let url = folder.url("damaged.pdf")
        try Data("not a pdf".utf8).write(to: url)
        let all = Set(ModuleContentKind.allCases)
        #expect(extractor.content(of: url, kinds: all) == ModuleContent())
    }

    @Test func givesNothingFromAMissingFile() {
        let all = Set(ModuleContentKind.allCases)
        #expect(extractor.content(of: folder.url("gone.pdf"), kinds: all) == ModuleContent())
    }

    @Test func givesNothingFromAFormatItDoesNotRead() throws {
        let url = folder.url("data.zip")
        try Data([0x50, 0x4B, 0x03, 0x04]).write(to: url)
        let all = Set(ModuleContentKind.allCases)
        #expect(extractor.content(of: url, kinds: all) == ModuleContent())
    }

    private func isPNG(_ data: Data) -> Bool {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47])
    }

    /// Treewise recognizes no text: a scan without a text layer gives none (ADR 0061).
    @Test func readsNoTextOfAScan() throws {
        let url = folder.url("scan.pdf")
        try ContentFixtures.writeScannedPDF(lines: ["Invoice 4711"], to: url)
        let content = extractor.content(of: url, kinds: [.text, .positionedText])
        #expect(content.text == nil)
        #expect(content.positionedText == nil)
    }

    // MARK: - A sender's logo (ADR 0163)

    @Test(.tags(.textRecognition), .needsTextRecognition)
    func readsTheTextInThePicturesOfTheFirstPage() throws {
        let url = folder.url("letter.pdf")
        try ContentFixtures.writeLetterheadPDF(
            logo: ["GEMEENTE", "BROEKHOVEN"], text: ["Advies", "Datum: 27-05-2026"], to: url)
        let content = ContentExtractor().content(of: url, kinds: [.text, .pictureText])
        #expect(content.pictureText?.map { $0.uppercased() } == ["GEMEENTE", "BROEKHOVEN"])
        #expect(content.text?.contains("BROEKHOVEN") == false, "the text layer is apart")
    }

    /// Each way of recognizing reads a plain logo, so the measurement can compare their
    /// time (ADR 0163).
    @Test(
        .tags(.textRecognition), .needsTextRecognition,
        arguments: ContentExtractor.Recognition.allCases)
    func everyWayOfRecognizingReadsALogo(_ recognition: ContentExtractor.Recognition) throws {
        let url = folder.url("letter.pdf")
        try ContentFixtures.writeLetterheadPDF(
            logo: ["GEMEENTE", "BROEKHOVEN"], text: ["Advies"], to: url)
        let content = ContentExtractor(recognition: recognition)
            .content(of: url, kinds: [.text, .pictureText])
        #expect(content.pictureText?.map { $0.uppercased() } == ["GEMEENTE", "BROEKHOVEN"])
    }

    /// A logo is not always at the top: one at the foot of the page is read too.
    @Test(.tags(.textRecognition), .needsTextRecognition)
    func readsTheTextInAPictureAtTheFootOfThePage() throws {
        let url = folder.url("letter.pdf")
        try ContentFixtures.writeLetterheadPDF(
            logo: ["GEMEENTE", "BROEKHOVEN"], text: ["Advies", "Datum: 27-05-2026"],
            logoAtFoot: true, to: url)
        let content = ContentExtractor().content(of: url, kinds: [.text, .pictureText])
        #expect(content.pictureText?.map { $0.uppercased() } == ["GEMEENTE", "BROEKHOVEN"])
    }

    /// A letter names its sender in a sentence too: the logo is a picture elsewhere on the
    /// page, so it stays, though the page's text holds the same words.
    @Test(.tags(.textRecognition), .needsTextRecognition)
    func readsALogoWhoseWordsTheTextAlsoHolds() throws {
        let url = folder.url("letter.pdf")
        try ContentFixtures.writeLetterheadPDF(
            logo: ["GEMEENTE", "BROEKHOVEN"],
            text: ["Advies", "Bezwaar maakt u bij de gemeente Broekhoven"], to: url)
        let content = ContentExtractor().content(of: url, kinds: [.text, .pictureText])
        #expect(content.pictureText?.map { $0.uppercased() } == ["GEMEENTE", "BROEKHOVEN"])
    }

    @Test(.tags(.textRecognition), .needsTextRecognition)
    func leavesOutTheTextThePageHolds() throws {
        let url = folder.url("typed.pdf")
        try ContentFixtures.writePDF(pages: [["Bakkerij De Korst", "Factuur"]], to: url)
        let content = ContentExtractor().content(of: url, kinds: [.text, .pictureText])
        #expect(content.pictureText?.isEmpty ?? true)
    }

    /// Warming loads the model with a word, not a blank picture, which Vision might
    /// pass over without loading it (ADR 0163).
    @Test(.tags(.textRecognition), .needsTextRecognition)
    func warmingTheRecognitionReadsAWord() {
        let lines = ContentExtractor().warmRecognition()
        #expect(lines.map { $0.uppercased() } == ["TREEWISE"])
    }

    @Test func readsNoPicturesUnlessDeclared() throws {
        let url = folder.url("letter.pdf")
        try ContentFixtures.writeLetterheadPDF(
            logo: ["GEMEENTE", "BROEKHOVEN"], text: ["Advies"], to: url)
        #expect(ContentExtractor().content(of: url, kinds: [.text]).pictureText == nil)
    }
}
