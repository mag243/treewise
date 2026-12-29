import SwiftUI
import TreewiseCore
import TreewiseUI

/// Go to Folder over the folder shown (ADR 0213), where no sidebar has its field: a folder
/// chosen opens in the window, Cancel leaves the user where they were.
struct GoToFolderSheet: View {
    let browser: BrowserState
    let search: GoToFolderSearch
    @Environment(\.dismiss) private var dismiss
    @State private var isFieldInUse = false

    var body: some View {
        @Bindable var model = search.model
        NavigationStack {
            List {
                Section {
                    GoToFolderField(
                        text: $model.text, isInUse: $isFieldInUse, moveMark: model.moveMark(by:),
                        open: openMarked,
                        cancel: { dismiss() }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                GoToFolderResults(model: model, settings: browser.settings, open: open)
            }
            .navigationTitle(Text("Go to Folder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onAppear { isFieldInUse = true }
        .task { await search.run() }
        .onDisappear { search.end() }
        .modifier(FolderMarksLookedAt(model: model))
    }

    private func openMarked() {
        Task {
            if let row = await search.model.chosenRow() { open(row.id) }
        }
    }

    private func open(_ folder: FileItem.ID) {
        dismiss()
        Task { await browser.navigate(pane: 0, to: folder) }
    }
}

/// Looks at the marks of the folders listed (ADR 0210).
struct FolderMarksLookedAt: ViewModifier {
    let model: GoToFolderModel?

    func body(content: Content) -> some View {
        let folders = model?.rows.map(\.id) ?? []
        content.task(id: folders) { NameServices.folderPatterns.look(at: folders) }
    }
}
