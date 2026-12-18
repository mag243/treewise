import Foundation
import PDFKit
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

/// The sample files to try the names on (ADR 0178): folders whose names follow a pattern,
/// with a few files that do not, so a proposal is found at once.
@Suite struct SampleTreeNamesTests {
    private let folder: TempDirectory
    private var samples: URL { folder.url(SampleTree.folderName) }

    init() throws {
        folder = try TempDirectory()
    }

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

    /// The invoices are named by date and sender, and one by its sender alone, which gets
    /// the date written in it.
    @Test(arguments: [
        ("en", "Documents/Invoices"), ("nl", "Documenten/Facturen"), ("de", "Dokumente/Rechnungen"),
    ])
    func theInvoicesNameTheOnesWithoutADate(language: String, path: String) async throws {
        try SampleTree(language: language).make(at: samples)
        let invoices = samples.appendingPathComponent(path)
        let names = try FileManager.default.contentsOfDirectory(atPath: invoices.path)
            .filter { $0.hasSuffix(".pdf") }.sorted()
        let module = FileNamePatternsModule()
        let template = module.derivedTemplate(
            fromNames: names, folderName: invoices.lastPathComponent)
        #expect(template == "{date:yyyy-MM-dd} {text}")

        let undated = names.filter { $0.first?.isNumber == false }
        #expect(undated.count == 1)
        #expect(names.count - undated.count >= 3, "the least a pattern is recognized from")
        let builder = NameRequestBuilder()
        for name in undated {
            let url = invoices.appendingPathComponent(name)
            let date = FileDateReader().suggestedDate(of: url, isOnlyOnline: false)
            #expect(date?.source == .insideFile, "\(name) has its date inside")
            #expect(date?.year == 2026 && date?.month == 6, "\(name)")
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

    /// One sender's folder names its invoices by date and the folder's own name, so its two
    /// scans get a whole name: the date written in them and the folder's.
    @Test(arguments: [
        ("en", "Documents/Invoices/Greenfield Energy"),
        ("nl", "Documenten/Facturen/Groenveld Energie"),
        ("de", "Dokumente/Rechnungen/Grünfeld Energie"),
    ])
    func aSendersFolderNamesItsScansAfterItself(language: String, path: String) async throws {
        try SampleTree(language: language).make(at: samples)
        let sender = samples.appendingPathComponent(path)
        let names = try FileManager.default.contentsOfDirectory(atPath: sender.path).sorted()
        let module = FileNamePatternsModule()
        #expect(
            module.derivedTemplate(fromNames: names, folderName: sender.lastPathComponent)
                == "{date:yyyy-MM-dd} {folder}")

        let scans = names.filter { $0.hasPrefix("Scan") }
        #expect(scans.count == 2)
        #expect(names.count - scans.count >= 3, "the least a pattern is recognized from")
        let builder = NameRequestBuilder()
        for name in scans {
            let url = sender.appendingPathComponent(name)
            let date = FileDateReader().suggestedDate(of: url, isOnlyOnline: false)
            #expect(date?.source == .insideFile, "\(name) has its date inside")
            #expect(date?.year == 2026 && [4, 5].contains(date?.month ?? 0), "\(name)")
            #expect(
                PDFDocument(url: url)?.string?.contains(sender.lastPathComponent) == true,
                "\(name)'s sender")
            let item = FileItem(
                id: FileItem.ID(url.path), name: name, kind: .file,
                parentID: FileItem.ID(sender.path), volume: VolumeID("test"),
                modified: .now, size: 1)
            let values = try await module.fieldValues(
                for: builder.request(for: item, siblings: []))
            #expect(values.first?["date"] != nil, "\(name) gets a date")
        }
    }

    /// The guide beside the top folders says what to try, by the names of the folders and
    /// files that are there and of the app's commands, in the language.
    @Test(arguments: [
        (
            "en", "Start here.pdf", "Photos/Summer 2026", "Documents/Invoices/Greenfield Energy",
            ["Rename with Suggestions", "Suggest Names for Whole Folder", "Save as Template"]
        ),
        (
            "nl", "Begin hier.pdf", "Foto’s/Zomer 2026", "Documenten/Facturen/Groenveld Energie",
            [
                "Wijzig naam met voorstellen", "Stel namen voor de hele map voor",
                "Bewaar als sjabloon",
            ]
        ),
        (
            "de", "Hier starten.pdf", "Fotos/Sommer 2026", "Dokumente/Rechnungen/Grünfeld Energie",
            [
                "Mit Vorschlägen umbenennen", "Namen für ganzen Ordner vorschlagen",
                "Als Vorlage sichern",
            ]
        ),
    ])
    func theGuideSaysWhatToTryWhere(
        language: String, name: String, photos: String, invoices: String, commands: [String]
    ) throws {
        try SampleTree(language: language).make(at: samples)
        let guide = PDFDocument(url: samples.appendingPathComponent(name))?.string ?? ""
        // A paragraph breaks a line where it likes, so the words are compared apart.
        let words = Set(guide.split(whereSeparator: \.isWhitespace).map(String.init))
        for path in [photos, invoices] {
            #expect(
                FileManager.default.fileExists(atPath: samples.appendingPathComponent(path).path))
            for word in (path as NSString).lastPathComponent.split(separator: " ") {
                #expect(words.contains { $0.contains(word) }, "\(word) of \(path)")
            }
        }
        for command in commands {
            for word in command.split(separator: " ") {
                #expect(words.contains { $0.contains(word) }, "\(word) of \(command)")
            }
        }
        #expect(guide.contains("IMG_4127"))
        // A letter the page's letters do not hold is written as a question mark.
        #expect(!guide.contains("?"))
    }
}
