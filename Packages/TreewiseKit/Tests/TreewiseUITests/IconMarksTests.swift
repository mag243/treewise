import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseFileSystem
@testable import TreewiseUI

/// The marks on an icon say what they mean, and only those that show (ADR 0195).
@MainActor
@Suite struct IconMarksTests {
    private static let english = Locale(identifier: "en")

    @Test func anIconWithoutMarksSaysNothing() {
        #expect(IconMarks().text(locale: Self.english) == nil)
    }

    @Test(arguments: [
        (GitItemState.modified, "Git: modified"), (.new, "Git: new"),
        (.conflict, "Git: conflict"), (.ignored, "Git: ignored"),
    ])
    func gitsStateIsNamed(_ state: GitItemState, _ text: String) {
        #expect(IconMarks(git: state).text(locale: Self.english) == text)
    }

    @Test func gitComesBeforeThePattern() {
        #expect(
            IconMarks(git: .modified, folder: FolderMark(pattern: "Payslip {date}")).text(
                locale: Self.english)
                == "Git: modified\nName pattern: Payslip {date}")
    }

    @Test func theTemplateComesBeforeThePattern() {
        let marks = IconMarks(folder: FolderMark(pattern: "{date}", template: "Household Year"))
        #expect(
            marks.text(locale: Self.english)
                == "Follows template “Household Year”\nName pattern: {date}")
    }

    /// One mark at a time: the template's where a folder has both (ADR 0206).
    @Test func theTemplatesMarkGoesBeforeThePatterns() {
        #expect(FolderMark(pattern: "{date}", template: "Household").shows == .template)
        #expect(FolderMark(template: "Household").shows == .template)
        #expect(FolderMark(pattern: "{date}").shows == .pattern)
    }

    @Test func aMarkTurnedOffLeavesTheOther() async throws {
        let root = try TempDirectory()
        let store = FolderSettingsStore(directory: root.url("private"))
        let folder = FileItem.ID(try root.makeFolder("2026").path)
        var kept = FolderSettings(enabledModules: ["a"], templates: ["a": "{date}"])
        kept.remember(madeFrom: "t")
        await store.save(kept, forFolderAt: folder.rawValue)
        let template = FolderTemplate(id: "t", name: "Household", root: FolderTree(name: "{year}"))
        let patterns = FolderPatterns(store: store) { [template] }
        patterns.look(at: [folder])
        await patterns.settle()
        let settings = BrowserSettings(store: MemorySettingsStore())
        #expect(
            patterns.marks(settings)
                == [folder: FolderMark(pattern: "{date}", template: "Household")])
        #expect(patterns.followed == [folder: "Household"])
        settings.marksTemplates = false
        #expect(patterns.marks(settings) == [folder: FolderMark(pattern: "{date}")])
        settings.marksNamePatterns = false
        #expect(patterns.marks(settings).isEmpty)
    }

    @Test func aPatternKeptLaterShowsWithoutLookingAgain() async throws {
        let root = try TempDirectory()
        let store = FolderSettingsStore(directory: root.url("private"))
        let folder = FileItem.ID(try root.makeFolder("Payslips").path)
        let patterns = FolderPatterns(store: store)
        patterns.look(at: [folder])
        await patterns.settle()
        #expect(patterns.patterns.isEmpty)
        // The stream is followed once the task runs, which nothing else here waits for.
        while await store.saveListeners.isEmpty { await Task.yield() }
        await store.save(
            FolderSettings(enabledModules: ["a"], templates: ["a": "Payslip {date}"]),
            forFolderAt: folder.rawValue)
        while patterns.patterns.isEmpty { await Task.yield() }
        #expect(patterns.patterns == [folder: "Payslip {date}"])
    }

    @Test func eachMarkIsOnUnlessTurnedOff() {
        let store = MemorySettingsStore()
        #expect(BrowserSettings(store: store).marksNamePatterns)
        BrowserSettings(store: store).marksNamePatterns = false
        #expect(!BrowserSettings(store: store).marksNamePatterns)
        #expect(BrowserSettings(store: store).marksTemplates)
        BrowserSettings(store: store).marksTemplates = false
        #expect(!BrowserSettings(store: store).marksTemplates)
    }
}
