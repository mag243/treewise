import Foundation
import TreewiseCore
import TreewiseUI

/// The words of the note after moving or copying (ADR 0204).
enum TransferNoteText {
    static func text(for note: TransferNote) -> String {
        let folder = ShortName.text(note.folderName, most: ShortName.mostInTitle)
        guard let item = note.item.map({ ShortName.text($0, most: ShortName.mostInTitle) }) else {
            return note.mode == .move
                ? String(localized: "\(note.count) items moved to “\(folder)”.")
                : String(localized: "\(note.count) items copied to “\(folder)”.")
        }
        return note.mode == .move
            ? String(localized: "“\(item)” moved to “\(folder)”.")
            : String(localized: "“\(item)” copied to “\(folder)”.")
    }

    static func goTo(_ note: TransferNote) -> String {
        String(
            localized: "Go to “\(ShortName.text(note.folderName, most: ShortName.mostInTitle))”")
    }
}
