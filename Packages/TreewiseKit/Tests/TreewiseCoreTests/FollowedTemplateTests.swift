import Testing
import TreewiseCore
import TreewiseTestSupport

/// A folder follows the pattern of the template it came from until it has its own (ADR 0198).
@Suite struct FollowedTemplateTests {
    private static let free = "patterns"
    private static func names(_ pattern: String) -> FolderNameSettings {
        FolderNameSettings(enabledModules: [free], moduleOrder: [], patterns: [free: pattern])
    }
    private static func template(_ id: String, tax pattern: String?) -> FolderTemplate {
        FolderTemplate(
            id: id, name: id,
            root: FolderTree(
                name: "{year}",
                folders: [
                    FolderTree(name: "Tax", names: pattern.map(names)), FolderTree(name: "Bank"),
                ]))
    }
    private static let household = template("household", tax: "{date} {text}")
    private static let tax: FileItem.ID = "/Admin/2026/Tax"

    let store = MemoryFolderSettings()

    private func link(_ root: String, to ids: String...) async {
        var settings = FolderSettings(enabledModules: [], templates: [:])
        for id in ids { settings.remember(madeFrom: id) }
        await store.save(settings, forFolderAt: root)
    }

    private func own(_ pattern: String, at path: String) async {
        var settings = FolderSettings(enabledModules: [], templates: [:])
        settings.take(Self.names(pattern))
        settings.alwaysSkipped = ["notes.txt"]
        await store.save(settings, forFolderAt: path)
    }

    private func pattern(_ templates: [FolderTemplate]) async -> String? {
        await store.settings(of: Self.tax, following: templates).settings?.keptPattern
    }

    @Test func aFolderWithoutAPatternHasItsTemplates() async {
        await link("/Admin/2026", to: "household")
        #expect(await pattern([Self.household]) == "{date} {text}")
        #expect(await pattern([Self.template("household", tax: "{seq}")]) == "{seq}")
    }

    @Test func aFolderKeepsItsOwnPattern() async {
        await link("/Admin/2026", to: "household")
        await own("{text}", at: "/Admin/2026/Tax")
        let read = await store.settings(of: Self.tax, following: [Self.household])
        #expect(read.settings?.keptPattern == "{text}")
        #expect(read.template?.template.id == "household", "the template is still known")
        #expect(!read.follows)
    }

    @Test func aFolderNotLinkedFollowsNothing() async {
        #expect(await pattern([Self.household]) == nil)
        #expect(await store.settings(of: Self.tax, following: [Self.household]).template == nil)
    }

    @Test func theTemplateUsedLastCounts() async {
        await link("/Admin/2026", to: "club", "household")
        let club = Self.template("club", tax: "{seq}")
        #expect(await pattern([club, Self.household]) == "{date} {text}")
        #expect(await pattern([club]) == "{seq}", "one that is gone counts as none")
    }

    @Test func whatElseTheFolderKeepsStays() async {
        await link("/Admin/2026", to: "household")
        var settings = FolderSettings(enabledModules: [], templates: [:])
        settings.alwaysSkipped = ["notes.txt"]
        await store.save(settings, forFolderAt: Self.tax.rawValue)
        let read = await store.settings(of: Self.tax, following: [Self.household]).settings
        #expect(read?.alwaysSkipped == ["notes.txt"])
        #expect(read?.enabledModules == [Self.free])
    }

    @Test func aCopyOfTheTemplatesPatternBecomesFollowing() async {
        await link("/Admin/2026", to: "household")
        await link("/Admin/2025", to: "household")
        await own("{date} {text}", at: "/Admin/2026/Tax")
        await own("{text}", at: "/Admin/2025/Tax")
        await store.dropCopies(of: [Self.household])
        let changed = [Self.template("household", tax: "{seq}")]
        #expect(await pattern(changed) == "{seq}")
        #expect(
            await store.settings(of: "/Admin/2025/Tax", following: changed).settings?.keptPattern
                == "{text}")
        #expect(
            await store.settings(forFolderAt: Self.tax.rawValue)?.alwaysSkipped == ["notes.txt"])
    }

    @Test func aFolderThatStopsFollowingKeepsThePatternItHad() async {
        await link("/Admin/2026", to: "household")
        await link("/Admin/2025", to: "household")
        await own("{text}", at: "/Admin/2025/Tax")
        for root: FileItem.ID in ["/Admin/2026", "/Admin/2025"] {
            await store.keepPatterns(below: root, of: Self.household) { _ in true }
        }
        #expect(await pattern([]) == "{date} {text}")
        #expect(
            await store.settings(forFolderAt: "/Admin/2025/Tax")?.keptPattern == "{text}")
    }

    @Test func aFolderThatIsNotThereGetsNothing() async {
        await store.keepPatterns(below: "/Admin/2026", of: Self.household) { _ in false }
        #expect(await store.settings(forFolderAt: Self.tax.rawValue) == nil)
    }

    @Test func saysWhichFoldersFollowAndWhichKeepTheirOwn() async {
        for year in ["2023", "2024", "2025", "2026"] {
            await link("/Admin/\(year)", to: "household")
        }
        await own("{text}", at: "/Admin/2023/Tax")
        let found = await store.folders(
            madeFrom: "household", at: ["Tax"], following: [Self.household],
            isThere: { $0 != "/Admin/2025/Tax" })
        #expect(found.following == ["/Admin/2024/Tax", "/Admin/2026/Tax"])
        #expect(found.own == ["/Admin/2023/Tax"])
    }
}
