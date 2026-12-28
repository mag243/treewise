import SwiftUI
import TreewiseCore
import TreewiseUI

/// Follow Template on a folder, as on the Mac (ADR 0199): which folders in it get the
/// template's pattern and which keep their own, what it lacks, and the folders beside it
/// that fit too.
struct FollowTemplateSheet: View {
    let folder: FileItem
    let template: FolderTemplate
    let browser: BrowserState
    let undoManager: UndoManager
    @State private var model: FollowTemplateModel?
    /// Whether the folder could not be read.
    @State private var isUnreadable = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let model {
                    explanation(of: model)
                    FoldersThatFitRows(
                        folders: model.beside,
                        title: String(localized: "Folders beside it that fit too:"))
                    Section {
                        Button(title(of: model)) { follow(model) }
                            .accessibilityIdentifier("followTemplate")
                    } footer: {
                        Text("No files are renamed.")
                    }
                } else if isUnreadable {
                    Text("The folder’s structure could not be read.").foregroundStyle(.orange)
                } else {
                    ProgressView()
                }
            }
            .reportsSheetHeight()
            .navigationTitle(Text("Follow Template"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .sheetFitsContent()
        .task {
            model = await FollowTemplateModel.make(
                for: folder, template: template, links: NameServices.links(for: browser))
            isUnreadable = model == nil
        }
    }

    private func explanation(of model: FollowTemplateModel) -> some View {
        Section {
            ForEach(model.notes, id: \.self) { Text(verbatim: $0).font(.subheadline) }
        } header: {
            Text(verbatim: model.question)
                .font(.headline).foregroundStyle(Color.primary).textCase(nil)
        }
    }

    private func title(of model: FollowTemplateModel) -> String {
        let others = model.beside.checked.count
        return others == 0
            ? String(localized: "Follow Template")
            : String(localized: "Follow for \(others + 1) Folders")
    }

    private func follow(_ model: FollowTemplateModel) {
        Task {
            await model.follow(settings: NameServices.folderSettings, undoManager: undoManager)
            NameServices.templateFoldersChanged.tell()
        }
        dismiss()
    }
}

/// The folders that fit a template and follow none, each to be checked, with a row for all
/// above more than one; nothing without any.
struct FoldersThatFitRows: View {
    @Bindable var folders: FoldersThatFit
    let title: String

    var body: some View {
        if !folders.places.isEmpty {
            Section {
                if folders.places.count > 1 {
                    CheckedRow(
                        title: String(localized: "All \(folders.places.count) folders"),
                        isChecked: folders.all == .every
                    ) { folders.setAll(folders.all != .every) }
                }
                ForEach(folders.places) { place in
                    CheckedRow(
                        title: place.name, detail: place.note,
                        isChecked: folders.checked.contains(place.id)
                    ) { folders.checked.formSymmetricDifference([place.id]) }
                }
            } header: {
                Text(verbatim: title).textCase(nil)
            }
        }
    }
}
