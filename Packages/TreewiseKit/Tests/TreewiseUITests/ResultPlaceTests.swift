import Testing
import TreewiseCore
import TreewiseUI

/// How a result says the folder it is in (ADR 0202).
@Suite struct ResultPlaceTests {
    @Test(arguments: [
        ("/Users/me/Work/2025/Invoices", "/Users/me/Work", "2025 ▸ Invoices"),
        ("/Users/me/Work/2025", "/Users/me/Work", "2025"),
        ("/Users/me", "/", "Users ▸ me"),
        ("/Users/me/Workshop", "/Users/me/Work", "Users ▸ me ▸ Workshop"),
    ])
    func saysTheWayFromTheFolderSearched(place: String, folder: String, text: String) {
        #expect(ResultPlace.text(of: FileItem.ID(place), below: FileItem.ID(folder)) == text)
    }

    @Test func theFolderSearchedItselfHasNoWay() {
        #expect(ResultPlace.text(of: "/a", below: "/a") == nil)
    }
}
