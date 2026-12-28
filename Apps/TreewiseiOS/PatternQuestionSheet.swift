import SwiftUI
import TreewiseCore
import TreewiseUI

/// A pattern's question being asked, for `sheet(item:)`.
struct PatternQuestionAsked: Identifiable {
    let id = UUID()
    let question: PatternQuestion
}

/// What is asked before a changed pattern is kept, as on the Mac (ADR 0198, ADR 0211): the
/// template or only this folder, or, for a folder that came from no template, the same folder
/// in the other years.
struct PatternQuestionSheet: View {
    /// What the user chose; Cancel gives none.
    enum Answer {
        /// The pattern is this folder's own.
        case onlyHere
        /// Save it to the template or the years checked too.
        case elsewhere
    }

    let question: PatternQuestion
    let answer: (Answer) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                switch question {
                case .template(let model): TemplateQuestion(model: model, answer: end)
                case .years(let model): YearsQuestion(model: model, answer: end)
                }
            }
            .reportsSheetHeight()
            .navigationTitle(Text("Save Pattern"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .sheetFitsContent()
    }

    private func end(_ chosen: Answer) {
        answer(chosen)
        dismiss()
    }
}

/// The question's title above its pattern.
private struct AskedPattern: View {
    let title: String
    let names: FolderNameSettings

    var body: some View {
        let pattern = names.pattern ?? ""
        Section {
            Text(NameMarkColors.text(pattern, marks: NameMark.inPattern(pattern)))
                .font(.body.monospaced())
        } header: {
            Text(title).font(.headline).foregroundStyle(Color.primary).textCase(nil)
        }
    }
}

private struct TemplateQuestion: View {
    let model: SaveToTemplateModel
    let answer: (PatternQuestionSheet.Answer) -> Void
    @State private var savesToTemplate = true

    var body: some View {
        AskedPattern(
            title: String(localized: "Save this pattern for the template too?"),
            names: model.names)
        Section {
            CheckedRow(
                title: String(localized: "Template “\(model.templateName)”"), detail: model.reach,
                isChecked: savesToTemplate
            ) { savesToTemplate = true }
            CheckedRow(
                title: String(localized: "Only this folder"),
                detail: String(
                    localized:
                        "“\(model.folder.name)” gets its own pattern and does not follow the template."
                ),
                isChecked: !savesToTemplate
            ) { savesToTemplate = false }
        } footer: {
            Text("No files are renamed in other folders.")
        }
        Section {
            if savesToTemplate {
                Button("Save to Template") { answer(.elsewhere) }
                    .accessibilityIdentifier("savePatternToTemplate")
            } else {
                Button("Only This Folder") { answer(.onlyHere) }
                    .accessibilityIdentifier("savePatternOnlyHere")
            }
        }
    }
}

private struct YearsQuestion: View {
    @Bindable var model: PatternElsewhereModel
    let answer: (PatternQuestionSheet.Answer) -> Void

    private var hasEvery: Bool { model.checked.count == model.years.count }

    var body: some View {
        AskedPattern(
            title: String(localized: "Also save this pattern for “\(model.folder.name)” in:"),
            names: model.names)
        Section {
            if model.years.count > 1 {
                CheckedRow(
                    title: String(localized: "All \(model.years.count) years"),
                    isChecked: hasEvery
                ) { model.checked = hasEvery ? [] : Set(model.years.map(\.id)) }
            }
            ForEach(model.years) { year in
                CheckedRow(
                    title: year.label, pattern: year.pattern,
                    isChecked: model.checked.contains(year.id)
                ) { model.checked.formSymmetricDifference([year.id]) }
            }
        } footer: {
            Text("No files are renamed in other folders.")
        }
        Section {
            Button("Save in \(model.checked.count) More Years") { answer(.elsewhere) }
                .disabled(model.checked.isEmpty)
                .accessibilityIdentifier("savePatternInYears")
            Button("Only This Folder") { answer(.onlyHere) }
                .accessibilityIdentifier("savePatternOnlyHere")
        }
    }
}

/// A row that a tap checks: what it is, what that means or the pattern it has.
struct CheckedRow: View {
    let title: String
    var detail: String?
    var pattern: String?
    let isChecked: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            HStack {
                VStack(alignment: .leading) {
                    Text(verbatim: title).foregroundStyle(Color.primary)
                    if let detail {
                        Text(verbatim: detail).font(.footnote).foregroundStyle(Color.secondary)
                    }
                    if let pattern {
                        Text(NameMarkColors.text(pattern, marks: NameMark.inPattern(pattern)))
                            .font(.caption.monospaced())
                            .foregroundStyle(Color.primary)
                    }
                }
                Spacer()
                if isChecked { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .contentShape(.rect)
        }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}
