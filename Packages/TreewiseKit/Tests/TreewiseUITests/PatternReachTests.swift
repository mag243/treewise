import Testing
import TreewiseCore

@testable import TreewiseUI

/// Which folders change along with a template's pattern, in words (ADR 0198).
@MainActor
@Suite struct PatternReachTests {
    private func folders(_ years: Int...) -> [FileItem.ID] {
        years.map { FileItem.ID("/Admin/\($0)/Tax") }
    }

    @Test func saysThatNoOtherFolderFollows() {
        #expect(
            SaveToTemplateModel.reach(following: [], own: []) == "No other folder follows it.")
    }

    @Test func namesTheFoldersThatChangeAndTheOneThatKeepsItsOwn() {
        #expect(
            SaveToTemplateModel.reach(following: folders(2025), own: folders(2024))
                == "Also changes “2025 › Tax”. “2024 › Tax” keeps its own pattern.")
    }

    @Test func countsMoreThanThreeFolders() {
        #expect(
            SaveToTemplateModel.reach(following: folders(2022, 2023, 2024, 2025), own: [])
                == "Also changes 4 folders.")
    }
}
