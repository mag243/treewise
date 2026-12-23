import Testing
import TreewiseCore

/// A folder's name settings given to its template and to other folders, and found again in
/// the template (ADR 0198).
@Suite struct FolderPatternTests {
    private static let free = "patterns"
    private static let other = "other"
    private static let invoice = FolderNameSettings(
        enabledModules: [free], moduleOrder: [], patterns: [free: "{date} Invoice {text}"])
    private static let year = FolderTree(
        name: "{year}",
        folders: [
            FolderTree(name: "Tax {year}", folders: [FolderTree(name: "Returns")]),
            FolderTree(name: "{month} Payslips"),
        ])

    @Test func thePatternIsThatOfTheFirstAddOnOnThatHasOne() {
        let names = FolderNameSettings(
            enabledModules: [Self.other, Self.free], moduleOrder: [],
            patterns: [Self.free: "{date}", "off": "{text}"])
        #expect(names.pattern == "{date}")
    }

    @Test func anAddOnThatIsOffGivesNoPattern() {
        let names = FolderNameSettings(
            enabledModules: [Self.other], moduleOrder: [], patterns: [Self.free: "{date}"])
        #expect(names.pattern == nil)
    }

    @Test func findsAFolderByTheNameItsFieldsMake() {
        #expect(
            Self.year.path(ofDiskPath: ["tax 2026", "Returns"], year: 2026)
                == ["Tax {year}", "Returns"])
        #expect(Self.year.path(ofDiskPath: ["Tax 2025"], year: 2026) == nil)
        #expect(Self.year.path(ofDiskPath: [], year: 2026) == [])
    }

    @Test func aFolderMadeForEachMonthIsFoundFromAnyOfThem() throws {
        let made = Self.year.filling(year: 2026).folders.map(\.name)
        let last = try #require(made.last { $0.hasSuffix("Payslips") })
        #expect(Self.year.path(ofDiskPath: [last], year: 2026) == ["{month} Payslips"])
    }

    @Test func aYearsOwnFolderIsItsYearWithoutAPath() throws {
        let own = try #require(YearFolders.placeOrYear(of: "/Admin/2026"))
        #expect(own.year == "/Admin/2026" && own.path.isEmpty)
        let below = try #require(YearFolders.placeOrYear(of: "/Admin/2026/Q1/Tax"))
        #expect(below.year == "/Admin/2026" && below.path == ["Q1", "Tax"])
        #expect(YearFolders.placeOrYear(of: "/Admin") == nil)
    }

    @Test func setsTheNamesOfOneFolderOnly() {
        let set = Self.year.settingNames(Self.invoice, at: ["Tax {year}"])
        #expect(set.folder(at: ["Tax {year}"])?.names == Self.invoice)
        #expect(set.folder(at: ["Tax {year}", "Returns"])?.names == nil)
        #expect(set.names == nil)
        #expect(set.removingNames(at: ["Tax {year}"]) == Self.year)
    }

    @Test func aFolderTakesTheNamesAndKeepsTheRest() {
        var settings = FolderSettings(enabledModules: [Self.other], templates: [:])
        settings.alwaysSkipped = ["notes.txt"]
        settings.remember(madeFrom: "household")
        settings.use(SavedPattern(id: "saved", name: "Saved", text: "{text}"), for: Self.free)
        settings.take(Self.invoice)
        #expect(settings.keptPattern == "{date} Invoice {text}")
        #expect(settings.enabledModules == [Self.free])
        #expect(settings.savedPatternLinks.isEmpty, "the pattern was not picked here")
        #expect(settings.alwaysSkipped == ["notes.txt"])
        #expect(settings.madeFrom == ["household"])
    }
}
