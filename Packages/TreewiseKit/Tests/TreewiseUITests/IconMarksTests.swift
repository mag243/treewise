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
            IconMarks(git: .modified, pattern: "Payslip {date}").text(locale: Self.english)
                == "Git: modified\nName pattern: Payslip {date}")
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
        while patterns.revision == 0 { await Task.yield() }
        await patterns.settle()
        #expect(patterns.patterns == [folder: "Payslip {date}"])
    }

    @Test func thePatternsMarkIsOnUnlessTurnedOff() {
        let store = MemorySettingsStore()
        #expect(BrowserSettings(store: store).marksNamePatterns)
        BrowserSettings(store: store).marksNamePatterns = false
        #expect(!BrowserSettings(store: store).marksNamePatterns)
    }
}
