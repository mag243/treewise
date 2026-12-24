import AppKit
import TreewiseCore
import TreewiseUI

/// What a half of the window shows of a search (ADR 0202).
extension PaneController {
    /// Shows the search bar while the user searches here: with the keyboard in the search
    /// field, or as long as there is something asked, so nothing is hidden unnoticed.
    func followSearch(of tab: TabModel.ID, results: Int, isFocused: Bool) {
        browser.followHiddenFiles(in: tab)
        let isAsked = browser.content(of: tab).search.isActive
        searchBar.isHidden = !(isAsked || (isFocused && model.isInSearchField))
        searchLine.isHidden = searchBar.isHidden
        searchBar.show(tab, results: results)
    }

    /// Says that nothing was found, with a way to look in the subfolders too.
    func showNothingFound(content: TreewiseUI.TabContent) {
        message.stringValue = ListPlaceholder.text(
            query: content.query.trimmingCharacters(in: .whitespaces),
            hasFilters: content.search.hasFilters, locale: .autoupdatingCurrent)
        message.textColor = .secondaryLabelColor
        messageRows.isHidden = false
        lookBelow.isHidden = !content.search.isActive || content.showsResults
    }

    /// The folder of the one result selected, for the status bar.
    func place(ofSelected selected: [FileItem], content: TreewiseUI.TabContent) -> String? {
        guard content.showsResults, selected.count == 1, let folder = content.folder,
            let place = selected[0].parentID
        else { return nil }
        return ResultPlace.text(of: place, below: folder.id)
    }
}
