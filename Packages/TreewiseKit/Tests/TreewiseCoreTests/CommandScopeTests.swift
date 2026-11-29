import Testing
import TreewiseCore

/// Which items a command applies to: folders and files by their own name patterns, every
/// item against its own line (ADR 0155).
@Suite struct CommandScopeTests {
    private let images = CommandScope(
        folders: false, folderNames: "*", files: true, fileNames: "*.png, *.jpg, *.heic")
    private let xcode = CommandScope(
        folders: true, folderNames: "*.xcodeproj, *.xcworkspace", files: true,
        fileNames: "Package.swift")

    private func folder(_ name: String) -> CommandScope.Item { .init(name: name, isFolder: true) }
    private func file(_ name: String) -> CommandScope.Item { .init(name: name, isFolder: false) }

    @Test(arguments: [
        ("*", "Makefile", true), ("*.*", "Makefile", false), ("*.png", "IMG_01.PNG", true),
        ("*.png", "photo.png.bak", false), ("IMG_*.jpg", "IMG_2041.jpg", true),
        ("IMG_*.jpg", "DSC_2041.jpg", false), ("?.txt", "a.txt", true), ("?.txt", "ab.txt", false),
        ("*.tar.gz", "backup.tar.gz", true), ("node_modules", "node_modules", true),
        ("node_modules", "node_modules_old", false), ("Café.md", "Cafe\u{301}.md", true),
        ("*a*b*", "xaybz", true), ("*a*b*", "xbya", false), ("[abc].txt", "[abc].txt", true),
    ])
    func matchesANameAgainstAPattern(pattern: String, name: String, matches: Bool) {
        let scope = CommandScope(folders: false, folderNames: "*", files: true, fileNames: pattern)
        #expect(scope.applies(to: [file(name)]) == matches)
    }

    @Test func appliesToAnythingByDefault() {
        #expect(CommandScope.anything.applies(to: [folder("Sources"), file("notes.md")]))
    }

    @Test func appliesWhenEveryItemMatchesItsOwnLine() {
        #expect(images.applies(to: [file("header.jpg"), file("mock-up.png")]))
        #expect(xcode.applies(to: [folder("tidepool.xcodeproj"), file("Package.swift")]))
    }

    @Test func doesNotApplyWhenOneItemDoesNot() {
        #expect(!images.applies(to: [file("header.jpg"), file("notes.md")]))
        #expect(!xcode.applies(to: [folder("Sources"), file("Package.swift")]))
    }

    @Test func aFolderIsMatchedOnlyAgainstTheFoldersLine() {
        #expect(!images.applies(to: [folder("pictures.png")]))
    }

    @Test func aFileIsMatchedOnlyAgainstTheFilesLine() {
        let folders = CommandScope(folders: true, folderNames: "*", files: false, fileNames: "*")
        #expect(folders.applies(to: [folder("docs")]))
        #expect(!folders.applies(to: [file("docs")]))
    }

    @Test func patternsAreDividedByCommasWithSpacesAroundThemLeftOut() {
        let scope = CommandScope(
            folders: false, folderNames: "*", files: true, fileNames: " *.md ,*.txt")
        #expect(scope.applies(to: [file("a.md"), file("b.txt")]))
    }

    @Test func neitherLineTickedIsAProblemAndAppliesToNothing() {
        let scope = CommandScope(folders: false, folderNames: "*", files: false, fileNames: "*")
        #expect(scope.problem == .nothingTicked)
        #expect(!scope.applies(to: [file("a.md")]))
    }

    @Test(arguments: ["", "*.png, ", "*.png,,*.jpg", "  "])
    func anEmptyPatternOnATickedLineIsAProblem(names: String) {
        let scope = CommandScope(folders: true, folderNames: "*", files: true, fileNames: names)
        #expect(scope.problem == .emptyPattern)
        #expect(!scope.applies(to: [folder("docs")]))
    }

    @Test func anEmptyPatternOnALineNotTickedIsNoProblem() {
        let scope = CommandScope(folders: true, folderNames: "*", files: false, fileNames: "")
        #expect(scope.problem == nil)
    }
}
