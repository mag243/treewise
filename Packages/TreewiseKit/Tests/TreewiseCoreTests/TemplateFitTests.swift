import Testing
import TreewiseCore

/// Whether an existing folder has the structure of a template (ADR 0199).
@Suite struct TemplateFitTests {
    private static let year = FolderTemplate(
        id: "y", name: "Year",
        root: FolderTree(
            name: "{year}",
            folders: [
                FolderTree(name: "Tax {year}", folders: [FolderTree(name: "Returns")]),
                FolderTree(name: "Bank"),
            ]))

    private static func tree(_ name: String, _ folders: [FolderTree]) -> FolderTree {
        FolderTree(name: name, folders: folders)
    }
    private static let tax = tree("Tax 2025", [tree("Returns", [])])

    @Test func aFolderWithEveryFolderFitsAlsoWithMore() {
        let folder = Self.tree("2025", [Self.tax, Self.tree("bank", []), Self.tree("Car", [])])
        #expect(Self.year.fits(folder))
        #expect(Self.year.foldersLacking(in: folder).isEmpty)
    }

    @Test func aFolderThatLacksOneDoesNotFit() {
        let folder = Self.tree("2025", [Self.tree("Tax 2025", []), Self.tree("Bank", [])])
        #expect(!Self.year.fits(folder))
        #expect(Self.year.foldersLacking(in: folder) == [["Tax 2025", "Returns"]])
    }

    @Test func aLackingFolderIsNamedWithoutThoseInIt() {
        #expect(
            Self.year.foldersLacking(in: Self.tree("2025", [Self.tree("Bank", [])]))
                == [["Tax 2025"]])
    }

    @Test func aRootOfAYearFitsOnlyAYear() {
        #expect(!Self.year.fits(Self.tree("Archive", [Self.tax, Self.tree("Bank", [])])))
    }

    @Test func aRootOfTextFitsAnyName() {
        let client = FolderTemplate(
            name: "Client", root: Self.tree("{text}", [Self.tree("Invoices", [])]))
        #expect(client.fits(Self.tree("Client A", [Self.tree("Invoices", [])])))
    }

    @Test func aRootOfPlainTextFitsThatName() {
        let project = FolderTemplate(
            name: "P", root: Self.tree("Project", [Self.tree("Notes", [])]))
        #expect(project.fits(Self.tree("project", [Self.tree("Notes", [])])))
        #expect(!project.fits(Self.tree("Other", [Self.tree("Notes", [])])))
    }

    @Test func aTemplateOfARootAloneFitsNothing() {
        #expect(
            !FolderTemplate(name: "R", root: Self.tree("{year}", [])).fits(Self.tree("2025", [])))
    }
}
