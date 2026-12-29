import SwiftUI
import TreewiseCore
import TreewiseUI

/// The patterns the name overview proposes with (ADR 0129), one block for each add-on it
/// offers, as the Mac's add-on blocks: where the pattern comes from, the pattern itself to
/// type over, and the patterns to take instead.
struct NameReviewPatterns: View {
    let model: NameReviewModel
    let undoManager: UndoManager
    /// Opens Settings' saved patterns.
    let editSaved: () -> Void

    var body: some View {
        ForEach(model.modules) { module in
            PatternBlock(
                model: model, module: module, undoManager: undoManager, editSaved: editSaved)
        }
        // Only where a pattern holds a field no add-on that is on fills (ADR 0159).
        if model.mayLeaveOutUnfilledFields || model.leavesOutUnfilledFields {
            Toggle(
                NameReviewText.leaveOutUnfilledFields,
                isOn: Binding(
                    get: { model.leavesOutUnfilledFields },
                    set: { on in Task { await model.leaveOutUnfilledFields(on) } }))
        }
    }
}

/// One add-on's pattern.
private struct PatternBlock: View {
    let model: NameReviewModel
    let module: NameReviewModule
    let undoManager: UndoManager
    let editSaved: () -> Void
    /// The pattern as typed.
    @State private var typed = ""
    /// How many changes of it are on their way to the review.
    @State private var passing = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(NameReviewText.name(of: module)).font(.headline)
                Text(
                    model.followedTemplateName(for: module.id).map {
                        String(localized: "from template “\($0)”")
                    } ?? NameReviewText.origin(of: module)
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            NameTextField(
                text: Binding(get: { typed }, set: { pass($0) }), marks: NameMark.inPattern(typed),
                style: .init(
                    font: .monospacedSystemFont(
                        ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize,
                        weight: .regular),
                    placeholder: String(localized: "Pattern"), identifier: "pattern"),
                keywords: { [model, id = module.id, fields = module.description.names.fields] in
                    CompletionKeywords.pattern(
                        fields: fields, offAddOns: model.offAddOns(besides: id), on: .today)
                })
            if let problem = module.templateProblem {
                Text(NameReviewText.text(for: problem)).font(.caption).foregroundStyle(.orange)
            }
            choices
        }
        .padding(.vertical, 4)
        .onChange(of: module.templateText, initial: true) { showPatternInUse() }
    }

    /// Passes on what is typed as it is typed, as on the Mac, so that Rename and Save Folder
    /// Settings use what shows, also without Return.
    private func pass(_ text: String) {
        guard text != typed else { return }
        typed = text
        passing += 1
        Task {
            await model.setTemplate(module.id, to: text)
            passing -= 1
            showPatternInUse()
        }
    }

    /// Shows the review's pattern, as one picked from the menu. While typing goes on it is
    /// behind, and it leaves out the spaces at the ends, which stay as typed.
    private func showPatternInUse() {
        guard passing == 0,
            let text = model.modules.first(where: { $0.id == module.id })?.templateText,
            typed.trimmingCharacters(in: .whitespaces) != text
        else { return }
        typed = text
    }

    private var choices: some View {
        HStack(spacing: 16) {
            if module.origin == .notRecognized {
                Button("Use Your Default: \(model.defaultPattern)") {
                    Task { await model.useDefaultPattern(module.id) }
                }
            }
            NameReviewPatternMenu(
                model: model, module: module, undoManager: undoManager, editSaved: editSaved)
        }
        .font(.callout)
        .buttonStyle(.borderless)
    }
}
