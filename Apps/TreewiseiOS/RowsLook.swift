import Foundation
import TreewiseCore
import TreewiseUI

/// What every row of the folder's list depends on besides its own item: when it changes, all
/// rows are drawn again.
struct RowsLook: Equatable {
    let isNarrow: Bool
    let layout: TableColumnLayout
    let showsExtensions: Bool
    let iconLook: FileIconLook
    let showsResults: Bool
    /// The folder shown, from which a result's folder is told.
    let folder: FileItem.ID?
    /// The day, as a date reads Today or Yesterday.
    let day: Date

    @MainActor
    init(_ content: FolderCollection) {
        isNarrow = content.isNarrow
        layout = content.layout
        showsExtensions = content.settings.showsExtensions
        iconLook = content.settings.fileIconLook
        showsResults = content.showsResults
        folder = content.folder?.id
        day = Calendar.current.startOfDay(for: .now)
    }
}
