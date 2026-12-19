import Testing
import TreewiseUI

/// What every window shares of folder structure templates (ADR 0101).
@MainActor
@Suite struct FolderTemplatesStateTests {
    @Test func keepsTheNamesOfTheAddOnsFound() {
        let state = FolderTemplatesState()
        #expect(state.addOnNames.isEmpty)
        state.found(addOnNames: ["patterns": "File Name Patterns"])
        #expect(state.addOnNames == ["patterns": "File Name Patterns"])
    }
}
