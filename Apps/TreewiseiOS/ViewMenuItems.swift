import SwiftUI
import TreewiseCore
import TreewiseUI

/// The View menu's sorting and showing, in the View menu and, on a compact width, in the
/// folder's one menu (ADR 0132).
struct ViewMenuItems: View {
    let browser: BrowserState
    @Bindable var settings: BrowserSettings

    var body: some View {
        Picker("Sort By", selection: column) {
            Text("Name").tag(SortColumn.name)
            Text("Date Modified").tag(SortColumn.dateModified)
            Text("Size").tag(SortColumn.size)
            Text("Kind").tag(SortColumn.kind)
            // A search's results, from several folders (ADR 0202).
            if showsResults { Text("Folder").tag(SortColumn.folder) }
        }
        Picker("Order", selection: ascending) {
            Text("Ascending").tag(true)
            Text("Descending").tag(false)
        }
        Divider()
        Toggle("Show Hidden Files", isOn: $settings.showsHiddenFiles)
        Toggle("Show File Extensions", isOn: $settings.showsExtensions)
    }

    private var tab: TabModel.ID { browser.layout.focusedPane.activeTabID }
    private var showsResults: Bool { browser.content(of: tab).showsResults }
    /// How the list is sorted: by folder only while it shows results.
    private var sort: ItemSort { browser.shownSort(of: tab, pane: 0) }

    private var column: Binding<SortColumn> {
        Binding(
            get: { sort.column },
            set: { browser.sort(by: $0, ascending: sort.ascending) })
    }

    private var ascending: Binding<Bool> {
        Binding(
            get: { sort.ascending },
            set: { browser.sort(by: sort.column, ascending: $0) })
    }
}
