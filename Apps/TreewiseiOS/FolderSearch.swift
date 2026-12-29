import SwiftUI
import TreewiseCore
import TreewiseUI

/// What the folder view shows of a search besides its results.
struct SearchShown: Equatable {
    /// Whether the search field is in use.
    var isInUse = false
    /// Whether the bar shows though nothing is asked.
    var showsBar = false
    /// Whether the user went on in the list or to another folder, which the bar goes after.
    var isLeft = false
    /// Whether the sheet with the filters is open.
    var showsFilters = false
}

/// The folder's search field, which names the folder it searches, and the sheet with the
/// filters (ADR 0202, ADR 0212).
struct FolderSearch: ViewModifier {
    /// How long the bar stays after the field is left with nothing asked: about a double
    /// tap's time, so the list does not move away under the tap that left it.
    private static let barStays = Duration.milliseconds(350)

    let browser: BrowserState
    let tab: TabModel
    /// The name of the folder searched; empty until it is known.
    let folderName: String
    /// Whether the width is compact, where only Cancel ends the use of the field.
    let isCompact: Bool
    /// How many times Find was chosen, which gives the field the keyboard (ADR 0135).
    let findRequests: Int
    @Binding var shown: SearchShown
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .searchable(
                text: Binding(
                    get: { browser.content(of: tab.id).query },
                    set: { browser.setQuery($0, in: tab.id) }),
                isPresented: $shown.isInUse,
                prompt: folderName.isEmpty ? nil : Text("Search in \(folderName)")
            )
            .searchFocused($isFocused)
            .onChange(of: findRequests) { isFocused = true }
            // Another folder is searched anew, and its bar with the way back has to show.
            .onChange(of: tab.folder) {
                shown.isInUse = false
                shown.isLeft = shown.showsBar
            }
            .onChange(of: Use(isInUse: shown.isInUse, folder: tab.folder)) { before, now in
                if isCompact, before.isInUse, !now.isInUse, before.folder == now.folder {
                    browser.clearSearch(in: tab.id)
                }
            }
            .task(id: [shown.isInUse, shown.isLeft]) { await followUse() }
            .onChange(of: browser.settings.showsHiddenFiles) {
                browser.followHiddenFiles(in: tab.id)
            }
            .sheet(isPresented: $shown.showsFilters) {
                SearchFiltersSheet(search: browser.search(in: tab.id))
            }
    }

    /// Shows the bar once the field is in use, and hides it when the search is left. At full
    /// width the field losing the keyboard is not enough: a menu of the bar takes the keyboard
    /// from it too.
    private func followUse() async {
        if shown.isInUse { shown.showsBar = true }
        guard shown.isLeft || (isCompact && !shown.isInUse) else { return }
        try? await Task.sleep(for: Self.barStays)
        guard !Task.isCancelled else { return }
        // On iPadOS 18 the field stays in use, with Cancel beside it, after a touch in the list.
        if !isCompact, !browser.content(of: tab.id).search.isActive { shown.isInUse = false }
        if !shown.isInUse { shown.showsBar = false }
        shown.isLeft = false
    }

    /// The use of the field in one folder.
    private struct Use: Equatable {
        let isInUse: Bool
        let folder: FileItem.ID
    }
}
