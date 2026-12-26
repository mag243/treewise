import Testing
import TreewiseCore

/// What a piece of a folder's name finds in Go to Folder, and in what order (ADR 0205).
@Suite struct FolderQueryTests {
    private static let folders = [
        "Home/Administration/2025/Invoices", "Home/Administration/2026",
        "Home/Administration/2026/Invoices", "Home/Administration/2026/Invoices/Scans",
        "Home/Customers/Acme", "Home/Customers/Acme/Invoices", "Home/Customers/Acme/Photos",
        "Home/Pictures/2026 Holiday", "Home/Projects/Reinvest plan",
    ]

    private func found(_ text: String) -> [String] {
        let query = FolderQuery(text)
        return Self.folders.compactMap { folder in
            query.fit(of: names(folder)).map { (folder, $0) }
        }
        .sorted { $0.1 > $1.1 }.map(\.0)
    }

    private func names(_ folder: String) -> [String] {
        folder.split(separator: "/").map(String.init)
    }

    @Test(arguments: ["invoices 26", "26 invoices", "  INVOICES   26 ", "inv 2026", "adm 26 inv"])
    func piecesInAnyOrderFindTheFolder(text: String) {
        #expect(found(text).first == "Home/Administration/2026/Invoices")
    }

    @Test func everyPieceHasToFit() {
        #expect(found("invoices 2031").isEmpty)
        #expect(!found("acme invoices").contains("Home/Administration/2026/Invoices"))
    }

    @Test func aFolderWhoseOwnNameFitsComesBeforeWhatIsInIt() {
        #expect(
            found("acme") == [
                "Home/Customers/Acme", "Home/Customers/Acme/Invoices",
                "Home/Customers/Acme/Photos",
            ])
        #expect(found("26 invoices").last == "Home/Administration/2026/Invoices/Scans")
    }

    @Test func theStartOfAWordComesBeforeItsInside() {
        #expect(found("inv").last { !$0.hasSuffix("Scans") } == "Home/Projects/Reinvest plan")
        #expect(found("plan") == ["Home/Projects/Reinvest plan"])
    }

    @Test func aWholeNameComesBeforeALongerOne() {
        #expect(found("2026").first == "Home/Administration/2026")
        #expect(found("2026")[1] == "Home/Pictures/2026 Holiday")
    }

    @Test func accentsAndCapitalsDoNotMatter() {
        #expect(FolderQuery("financien").fit(of: ["Home", "Financiën"]) != nil)
        #expect(FolderQuery("FINANCIËN").fit(of: ["Home", "financien"]) != nil)
        #expect(FolderQuery("cafe").fit(of: ["Cafe\u{301}"]) != nil)
    }

    @Test(arguments: ["", "   "])
    func nothingTypedFindsNothing(text: String) {
        #expect(FolderQuery(text).isEmpty)
        #expect(found(text).isEmpty)
    }

    @Test func theFoundPiecesAreMarkedInTheNameAsItIsWritten() {
        let name = "2026 Financiën"
        let marked = FolderQuery("fin 26").marks(in: name).map { String(name[$0]) }
        #expect(marked == ["26", "Fin"])
        #expect(FolderQuery("x").marks(in: name).isEmpty)
        #expect(FolderQuery("20 026").marks(in: name).map { String(name[$0]) } == ["2026"])
    }

    @Test(arguments: [
        ("/Volumes/Backup", true), ("~/Documents", true), ("~", true), ("Sources/", true),
        ("../other", true), ("..", true), (".", true), (" ./a b", true),
        ("invoices 26", false), (".git", false), ("...", false), ("", false),
    ])
    func aPathIsNoSetOfPieces(text: String, isPath: Bool) {
        #expect(FolderQuery(text).isPath == isPath)
    }

    @Test func aPathMarksNothingInANameAsItsSpacesSeparateNoPieces() {
        #expect(FolderQuery("./a b").marks(in: "b").isEmpty)
    }
}
