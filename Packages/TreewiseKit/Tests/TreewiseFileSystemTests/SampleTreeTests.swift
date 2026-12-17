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
        #expect(tops == [documents, photos, work].sorted())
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

    // MARK: - Names to try the proposals on

    /// The summer's photos name the camera's after themselves: the pattern of the three
    /// dated ones, filled with the day the camera's was taken.
    @Test(arguments: [
        ("en", "Photos/Summer 2026", "Cornwall"), ("nl", "Foto’s/Zomer 2026", "Texel"),
        ("de", "Fotos/Sommer 2026", "Sylt"),
    ])
    func theSummersPhotosNameTheCamerasPhoto(
        language: String, path: String, place: String
    ) throws {
        try SampleTree(language: language).make(at: samples)
        let summer = samples.appendingPathComponent(path)
        let names = try FileManager.default.contentsOfDirectory(atPath: summer.path).sorted()
        #expect(names.count == 4)
        let template = FileNamePatternsModule().derivedTemplate(
            fromNames: names, folderName: summer.lastPathComponent)
        #expect(template == "{date:yyyy-MM-dd} \(place)")
        let taken = FileDateReader().suggestedDate(
            of: summer.appendingPathComponent("IMG_4127.jpg"), isOnlyOnline: false)
        #expect(taken == SuggestedDate(year: 2026, month: 7, day: 15, source: .insideFile))
    }

    /// The invoices are named by date and sender, and two by their sender alone, which get
    /// the date written in them.
    @Test(arguments: [
        ("en", "Documents/Invoices"), ("nl", "Documenten/Facturen"), ("de", "Dokumente/Rechnungen"),
    ])
    func theInvoicesNameTheOnesWithoutADate(language: String, path: String) async throws {
        try SampleTree(language: language).make(at: samples)
        let invoices = samples.appendingPathComponent(path)
        let names = try FileManager.default.contentsOfDirectory(atPath: invoices.path).sorted()
        let module = FileNamePatternsModule()
        let template = module.derivedTemplate(
            fromNames: names, folderName: invoices.lastPathComponent)
        #expect(template == "{date:yyyy-MM-dd} {text}")

        let undated = names.filter { $0.first?.isNumber == false }
        #expect(undated.count == 2)
        #expect(names.count - undated.count >= 3, "the least a pattern is recognized from")
        let builder = NameRequestBuilder()
        for name in undated {
            let url = invoices.appendingPathComponent(name)
            let date = FileDateReader().suggestedDate(of: url, isOnlyOnline: false)
            #expect(date?.source == .insideFile, "\(name) has its date inside")
            #expect(date?.year == 2026 && [5, 6].contains(date?.month ?? 0), "\(name)")
            let item = FileItem(
                id: FileItem.ID(url.path), name: name, kind: .file,
                parentID: FileItem.ID(invoices.path), volume: VolumeID("test"),
                modified: .now, size: 1)
            let values = try await module.fieldValues(
                for: builder.request(for: item, siblings: []))
            #expect(values.first?["date"] != nil, "\(name) gets a date")
            #expect(values.first?["text"] != nil, "\(name) keeps its sender")
        }
    }
}
