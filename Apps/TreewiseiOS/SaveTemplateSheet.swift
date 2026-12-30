import SwiftUI
import TreewiseCore
import TreewiseUI

/// Save as Template… (ADR 0091, ADR 0099, ADR 0160): the folder's tree read, its years
/// written as `{year}` and its months, quarters and halves as repeating folders, its name
/// proposed, and what is saved shown before Save. A name another template has asks to
/// replace it.
struct SaveTemplateSheet: View {
    let folder: FileItem.ID
    let browser: BrowserState
    @State private var name = ""
    @State private var tree: FolderTree?
    @State private var problem: String?
    /// Why the template could not be saved, while it is shown.
    @State private var saveProblem: String?
    @State private var isSaving = false
    /// Whether the folder follows the template saved (ADR 0199).
    @State private var follows = false
    /// The template it follows now.
    @State private var followed: FolderTemplate?
    @State private var folderName = ""
    @State private var isAskingToReplace = false
    @Environment(\.dismiss) private var dismiss

    /// How far a folder is set in for each level below the root.
    private static let indent: CGFloat = 20

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Name"), text: $name)
                        .accessibilityIdentifier("templateName")
                } footer: {
                    Text("The folders in it, at every depth. Files are not saved.")
                }
                if let tree {
                    Section {
                        ForEach(TemplateTreeRows.rows(of: tree), id: \.path) { row in
                            Label(row.tree.name, systemImage: "folder")
                                .padding(.leading, CGFloat(row.depth) * Self.indent)
                        }
                    }
                    Section {
                        Toggle("“\(folderName)” follows this template", isOn: $follows)
                            .accessibilityIdentifier("folderFollowsTemplate")
                    } footer: {
                        if let followed { Text("It follows “\(followed.name)” now.") }
                    }
                } else if let problem {
                    Section { Text(problem).foregroundStyle(.orange) }
                }
            }
            .reportsSheetHeight()
            .navigationTitle(Text("Save as Template"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: askToSave)
                        .disabled(tree == nil || trimmedName.isEmpty || isSaving)
                }
            }
            .confirmationDialog(
                String(localized: "A template named “\(trimmedName)” already exists."),
                isPresented: $isAskingToReplace, titleVisibility: .visible
            ) {
                Button("Replace", role: .destructive, action: save)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Replace it with this folder’s structure?")
            }
        }
        .sheetFitsContent()
        .modifier(TemplateProblemAlert(problem: $saveProblem))
        .task { await read() }
    }

    private func read() async {
        guard let item = try? await browser.fileSystem.item(at: folder) else {
            problem = String(localized: "The folder’s structure could not be read.")
            return
        }
        name = FolderTemplatesModel.proposedName(for: item)
        folderName = item.name
        followed = await NameServices.templateBar(for: browser).templates(madeFrom: folder).first
        // One that follows another template keeps doing so unless the user says otherwise.
        follows = followed == nil
        do {
            let read = try await NameServices.tree(of: item, in: browser.fileSystem)
            let template = FolderStructureRecognizer.template(
                of: read, yearAbove: YearFolders.year(of: item.id))
            try template.checkTemplate()
            tree = template
        } catch let found as FolderTree.Problem {
            problem = TemplateProblemText.text(for: found)
        } catch {
            problem = String(localized: "The folder’s structure could not be read.")
        }
    }

    private func askToSave() {
        if NameServices.templateList.template(named: trimmedName) != nil {
            isAskingToReplace = true
        } else {
            save()
        }
    }

    private func save() {
        guard let tree else { return }
        let (name, follows) = (trimmedName, follows)
        isSaving = true
        Task {
            defer { isSaving = false }
            let list = NameServices.templateList
            await list.save(tree, as: name)
            if let refused = list.problem {
                saveProblem = TemplateProblemText.text(for: refused)
                return
            }
            dismiss()
            guard follows, let saved = list.template(named: name) else { return }
            await NameServices.templateBar(for: browser).remember(
                made: folder, from: saved.id, yearBefore: nil)
            await NameServices.folderSettings.dropCopies(of: [saved])
            NameServices.templateFoldersChanged.tell()
        }
    }
}
