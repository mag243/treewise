import SwiftUI
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// Edit Folder on a folder of a template (ADR 0211): its name, with Insert Field for the
/// fields it takes (ADR 0096, ADR 0100), and the pattern the folders made from it name their
/// files by (ADR 0101). Done changes both with one Undo; what another add-on keeps for the
/// folder stays as it is.
struct TemplateFolderSheet: View {
    let row: TemplateTreeRows.Row
    let model: FolderTemplatesModel
    let settings: BrowserSettings
    /// The template's id.
    let id: String
    let undoManager: UndoManager
    @State private var name = ""
    @State private var pattern = ""
    /// Whether Remove took the name settings off.
    @State private var isRemoved = false
    /// Why the template does not take the change, while it is shown.
    @State private var refused: String?
    @State private var isSaving = false
    /// The add-ons for names and their fields, and those that are off (ADR 0157, ADR 0159).
    @State private var addOns: [CompletionKeywords.AddOnFields] = []
    @State private var offAddOns: [CompletionKeywords.AddOnFields] = []
    @Environment(\.dismiss) private var dismiss

    private var keywords: [CompletionKeyword] {
        CompletionKeywords.savedPattern(addOns: addOns, offAddOns: offAddOns, on: .today)
    }

    private var trimmedPattern: String { pattern.trimmingCharacters(in: .whitespaces) }

    /// Why the pattern typed cannot be used.
    private var problem: NameTemplate.Problem? {
        trimmedPattern.isEmpty ? nil : NameTemplate.problemInForm(of: trimmedPattern)
    }

    private var change: FolderTemplatesModel.PatternChange {
        let kept = row.tree.names?.pattern ?? ""
        if trimmedPattern.isEmpty { return isRemoved || !kept.isEmpty ? .remove : .keep }
        return trimmedPattern == kept ? .keep : .set(trimmedPattern)
    }

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                patternSection
            }
            .navigationTitle(Text("Edit Folder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                        .disabled(
                            name.trimmingCharacters(in: .whitespaces).isEmpty || problem != nil
                                || isSaving)
                }
            }
        }
        .onAppear {
            name = row.tree.name
            pattern = row.tree.names?.pattern ?? ""
        }
        .task {
            let split = await CompletionKeywords.addOns(
                from: NameServices.moduleHost, licence: .none, preferences: settings.addOns)
            addOns = split.on
            offAddOns = split.off
        }
        .modifier(TemplateProblemAlert(problem: $refused))
        .presentationDetents([.medium, .large])
        // It would stand over the title.
        .presentationDragIndicator(.hidden)
    }

    private var nameSection: some View {
        Section {
            // The menu sits beside the name, as on the Mac: a menu as a form's row of its
            // own opens only from its text, not from the rest of the row.
            HStack {
                NameTextField(
                    text: $name,
                    style: .init(
                        placeholder: String(localized: "Name"), identifier: "templateFolderName"),
                    keywords: { [isRoot = row.path.isEmpty] in
                        CompletionKeywords.template(atRoot: isRoot, on: .today)
                    })
                Menu("Insert Field") {
                    ForEach(
                        TemplateFieldChoices.offered(atRoot: row.path.isEmpty), id: \.field
                    ) { choice in
                        Button(choice.title) {
                            name = TemplateFieldChoices.name(name, adding: choice.field)
                        }
                    }
                }
                .fixedSize()
                .buttonStyle(.borderless)
            }
        } header: {
            Text("Name")
        }
    }

    private var patternSection: some View {
        Section {
            NameTextField(
                text: $pattern, marks: NameMark.inPattern(pattern),
                style: .init(
                    font: .monospacedSystemFont(
                        ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize,
                        weight: .regular),
                    placeholder: String(localized: "Pattern"),
                    identifier: "templatePatternField"),
                keywords: { keywords })
            HStack {
                Menu("Insert Field") {
                    ForEach(CompletionKeywords.insertable(keywords), id: \.name) { keyword in
                        Button {
                            insert(CompletionKeywords.inserted(keyword))
                        } label: {
                            Text(verbatim: "{\(keyword.name)}")
                            if !keyword.what.isEmpty { Text(verbatim: keyword.what) }
                        }
                    }
                }
                // The UI tests find it by it, as the name has one too.
                .accessibilityIdentifier("insertPatternField")
                Spacer()
                if row.tree.names != nil, !isRemoved {
                    Button("Remove", role: .destructive) {
                        pattern = ""
                        isRemoved = true
                    }
                    .accessibilityIdentifier("removeTemplateNameSettings")
                }
            }
            // Each its own control, not one that the whole row presses.
            .buttonStyle(.borderless)
        } header: {
            Text("Name pattern")
        } footer: {
            if let problem {
                Text(NameReviewText.text(for: problem)).foregroundStyle(.orange)
            }
        }
    }

    /// Puts `field` at the end, apart from what stands there.
    private func insert(_ field: String) {
        let separator = pattern.isEmpty || pattern.hasSuffix(" ") ? "" : " "
        pattern += separator + field
    }

    private func save() {
        let (name, change) = (name, change)
        isSaving = true
        Task {
            defer { isSaving = false }
            await model.changeFolder(
                row.path, of: id,
                to: .init(
                    name: name, pattern: change, newAddOn: AddOnDescription.defaultModuleID),
                undoManager: undoManager)
            refused = model.problem.map(TemplateProblemText.text(for:))
            if refused == nil { dismiss() }
        }
    }
}
