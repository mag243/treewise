import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

/// The sample files to try Treewise with (ADR 0178): a tree of made-up files that all open,
/// named in the device's language, made only where their folder is missing or empty.
@Suite struct SampleTreeTests {
    /// The most the whole tree takes on disk.
    private static let mostBytes = 5_000_000
    /// The fewest words a PDF holds beside its title and the line that it is a sample, the
    /// most words that line has, and the fewest lines of a text file.
    private static let fewestWords = 12
    private static let noteWords = 16
    private static let fewestLines = 6
    /// How far from the paper's edge every letter of a PDF stays, in points.
    private static let edge: CGFloat = 24

    private let folder: TempDirectory
    private var samples: URL { folder.url(SampleTree.folderName) }

    init() throws {
        folder = try TempDirectory()
    }

    /// Every file of the tree, by its path below the samples' folder.
    private func files() throws -> [String: URL] {
        var files: [String: URL] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: samples.path) {
            let url = samples.appendingPathComponent(path)
            if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                files[path] = url
            }
        }
        return files
    }

    @Test(arguments: [
        ("en", "Documents", "Photos", "Work", "Documents/Garden plan.pdf"),
        ("nl", "Documenten", "Foto’s", "Werk", "Documenten/Tuinplan.pdf"),
        ("de", "Dokumente", "Fotos", "Arbeit", "Dokumente/Gartenplan.pdf"),
        ("fr", "Documents", "Photos", "Work", "Documents/Garden plan.pdf"),
    ])
    func namesTheTreeInTheLanguage(
        language: String, documents: String, photos: String, work: String, file: String
    ) throws {
        #expect(try SampleTree(language: language).make(at: samples))
        let tops = try FileManager.default.contentsOfDirectory(atPath: samples.path).sorted()
        let guide = SampleTree.guide.text(in: language)
        let finances = SampleTree.finances.text(in: language)
        #expect(tops == [documents, photos, work, guide, finances].sorted())
        #expect(FileManager.default.fileExists(atPath: samples.appendingPathComponent(file).path))
    }

    @Test func holdsOnlyKindsItMakesWhole() throws {
        try SampleTree(language: "en").make(at: samples)
        let kinds = Set(try files().values.map(\.pathExtension))
        #expect(kinds == ["jpg", "pdf", "txt", "md", "rtf", "csv"])
    }

    @Test(arguments: ["en", "nl", "de"])
    func everyFileOpens(language: String) throws {
        try SampleTree(language: language).make(at: samples)
        for (path, url) in try files() {
            let data = try Data(contentsOf: url)
            #expect(!data.isEmpty, "\(path) is empty")
            switch url.pathExtension {
            case "jpg":
                let source = CGImageSourceCreateWithData(data as CFData, nil)
                let image = source.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
                #expect((image?.width ?? 0) > 0, "\(path) is no picture")
            case "pdf":
                let document = PDFDocument(data: data)
                #expect((document?.pageCount ?? 0) > 0, "\(path) has no page")
                let title = url.deletingPathExtension().lastPathComponent
                #expect(document?.string?.contains(title) == true, "\(path) lacks its title")
            case "rtf":
                let text = String(bytes: data, encoding: .ascii) ?? ""
                #expect(text.hasPrefix(#"{\rtf1"#) && text.hasSuffix("}\n"), "\(path) is no RTF")
                let opened = text.count { $0 == "{" }
                #expect(opened == text.count { $0 == "}" }, "\(path) has an open group")
            case "csv":
                let lines = (String(bytes: data, encoding: .utf8) ?? "").split(separator: "\n")
                #expect(lines.count > 1, "\(path) has no rows")
                let columns = Set(lines.map { $0.split(separator: ",").count })
                #expect(columns.count == 1 && columns.first != 1, "\(path) has ragged rows")
            default:
                #expect(String(bytes: data, encoding: .utf8)?.isEmpty == false, "\(path)")
            }
        }
    }

    /// The text of the PDF at `url`.
    private func text(ofPDF url: URL) -> String {
        PDFDocument(url: url)?.string ?? ""
    }

    /// A page that holds its title alone looks like a dialog when opened: every document
    /// holds what its name says, well beyond its title and the line that it is a sample.
    @Test(arguments: ["en", "nl", "de"])
    func everyDocumentHoldsMoreThanItsTitle(language: String) throws {
        try SampleTree(language: language).make(at: samples)
        for (path, url) in try files() {
            let title = url.deletingPathExtension().lastPathComponent
            switch url.pathExtension {
            case "pdf":
                let words = text(ofPDF: url).replacingOccurrences(of: title, with: "")
                    .split(whereSeparator: \.isWhitespace)
                #expect(words.count >= Self.fewestWords + Self.noteWords, "\(path) is bare")
            case "rtf", "md", "txt":
                let lines = (String(bytes: try Data(contentsOf: url), encoding: .utf8) ?? "")
                    .split(separator: "\n")
                #expect(lines.count >= Self.fewestLines, "\(path) is bare")
            default:
                break
            }
        }
    }

    @Test(arguments: ["en", "nl", "de"])
    func everyPDFKeepsItsTextOnThePage(language: String) throws {
        try SampleTree(language: language).make(at: samples)
        for (path, url) in try files() where url.pathExtension == "pdf" {
            let page = try #require(PDFDocument(url: url)?.page(at: 0))
            let paper = page.bounds(for: .mediaBox).insetBy(dx: Self.edge, dy: Self.edge)
            let text = (page.string ?? "") as NSString
            #expect(text.length == page.numberOfCharacters)
            for index in 0..<text.length {
                // iOS counts a filled area, which may touch the edge, as a space.
                let character = text.substring(with: NSRange(location: index, length: 1))
                if character.allSatisfy(\.isWhitespace) { continue }
                let letter = page.characterBounds(at: index)
                #expect(
                    letter.isEmpty || paper.contains(letter),
                    "\(path): a letter at \(Int(letter.minX)), \(Int(letter.minY)) leaves the page")
            }
        }
    }

    @Test(arguments: [
        ("en", "Documents/Garden plan.pdf", ["Lawn", "Terrace", "Pond", "lavender"]),
        ("nl", "Documenten/Tuinplan.pdf", ["Gazon", "Terras", "Vijver", "lavendel"]),
        ("de", "Dokumente/Gartenplan.pdf", ["Rasen", "Terrasse", "Teich", "Lavendel"]),
    ])
    func theGardenPlanNamesWhatItDraws(language: String, path: String, labels: [String]) throws {
        try SampleTree(language: language).make(at: samples)
        let plan = text(ofPDF: samples.appendingPathComponent(path))
        for label in labels {
            #expect(plan.contains(label), "\(label) is not on the plan")
        }
    }

    @Test(arguments: [
        ("en", "Documents/Invoices/Harbour Garage.pdf", "Total", "2026-06-02"),
        ("nl", "Documenten/Facturen/Garage De Haven.pdf", "Totaal", "2026-06-02"),
        ("de", "Dokumente/Rechnungen/Werkstatt am Hafen.pdf", "Summe", "2026-06-02"),
    ])
    func anInvoiceHoldsItsDateAndWhatItComesTo(
        language: String, path: String, total: String, date: String
    ) throws {
        try SampleTree(language: language).make(at: samples)
        let invoice = text(ofPDF: samples.appendingPathComponent(path))
        #expect(invoice.contains(total) && invoice.contains(date))
    }

    @Test func staysSmall() throws {
        try SampleTree(language: "en").make(at: samples)
        let bytes = try files().values.reduce(0) {
            $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        }
        #expect(bytes < Self.mostBytes)
    }

    @Test func datesItsFilesBeforeTheyWereMade() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try SampleTree(language: "en").make(at: samples, now: now)
        for (path, url) in try files() {
            let modified = try url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
            #expect((modified ?? now) < now, "\(path) is dated at the making")
        }
    }

    // MARK: - Only where the folder is missing or empty

    @Test func fillsAnEmptyFolder() throws {
        try folder.makeFolder(SampleTree.folderName)
        #expect(SampleTree.isMissingOrEmpty(samples))
        #expect(try SampleTree(language: "en").make(at: samples))
        #expect(try !files().isEmpty)
        #expect(!SampleTree.isMissingOrEmpty(samples))
    }

    @Test func leavesAFolderThatHoldsSomethingAsItIs() throws {
        try folder.makeFolder(SampleTree.folderName)
        try Data("mine".utf8).write(to: samples.appendingPathComponent("Mine.txt"))
        #expect(try !SampleTree(language: "en").make(at: samples))
        #expect(try Array(files().keys) == ["Mine.txt"])
    }

    @Test func leavesAFileOfItsNameAsItIs() throws {
        try Data("mine".utf8).write(to: samples)
        #expect(try !SampleTree(language: "en").make(at: samples))
        #expect(try Data(contentsOf: samples) == Data("mine".utf8))
    }

    @Test func makesTheSameTreeAgainOnceItIsGone() throws {
        try SampleTree(language: "en").make(at: samples)
        let first = try Set(files().keys)
        try FileManager.default.removeItem(at: samples)
        #expect(try SampleTree(language: "en").make(at: samples))
        #expect(try Set(files().keys) == first)
    }

    @Test func leavesNothingBesideTheFolder() throws {
        try SampleTree(language: "en").make(at: samples)
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: folder.path)
                == [SampleTree.folderName])
    }
}
