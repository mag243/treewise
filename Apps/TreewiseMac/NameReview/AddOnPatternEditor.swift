import AppKit
import TreewiseCore
import TreewiseUI

/// The editor of a pattern at the top of the overview, in the pattern's own place (ADR 0203):
/// a field over the whole width that grows with a long pattern, with Insert Field for those
/// the add-on and Treewise fill, and Done, kept until the pattern can be read. Below it what
/// is wrong with the pattern.
@MainActor
final class AddOnPatternEditor: NSStackView {
    private static let spacing: CGFloat = 4
    private static let rowSpacing: CGFloat = 8

    private let moduleID: String
    private let model: NameReviewModel
    private let pattern: PatternFieldDriver
    private let problem = NSTextField(labelWithString: "")
    /// Where two text fields run together, which the pattern allows but no repair can tell
    /// apart (ADR 0170).
    private let hint = NSTextField(wrappingLabelWithString: "")
    private lazy var done = ClosureButton(title: String(localized: "Done")) { [weak self] in
        self?.finish()
    }
    private let close: () -> Void

    init(module: NameReviewModule, model: NameReviewModel, close: @escaping () -> Void) {
        moduleID = module.id
        self.model = model
        self.close = close
        pattern = PatternFieldDriver(text: module.templateText)
        super.init(frame: .zero)
        let fields = module.description.names.fields
        let id = module.id
        let keywords: @MainActor () -> [CompletionKeyword] = { [model] in
            CompletionKeywords.pattern(
                fields: fields, offAddOns: model.offAddOns(besides: id), on: .today)
        }
        pattern.completes(keywords)
        let insert = InsertFieldButton(keywords: keywords) { [pattern] in pattern.insert($0) }
        insert.controlSize = .small
        orientation = .vertical
        alignment = .leading
        spacing = Self.spacing
        pattern.onChange = { text in Task { await model.setTemplate(id, to: text) } }
        pattern.onSubmit = { [weak self] in self?.finish() }
        pattern.field.setAccessibilityLabel(String(localized: "Pattern"))
        pattern.field.growsWithText = true
        done.controlSize = .small
        done.setAccessibilityIdentifier("patternDone")
        problem.font = TextStyle.small
        problem.textColor = Tint.problem
        hint.font = TextStyle.small
        hint.textColor = .secondaryLabelColor
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        hint.setAccessibilityIdentifier("patternHint")
        let row = NSStackView(views: [pattern.field, insert, done])
        row.spacing = Self.rowSpacing
        row.alignment = .top
        addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        addArrangedSubview(problem)
        addArrangedSubview(hint)
        show(module)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows what the add-on fills, and the problem of the pattern typed.
    func show(_ module: NameReviewModule) {
        done.isEnabled = module.templateProblem == nil
        problem.stringValue = module.templateProblem.map(NameReviewText.text(for:)) ?? ""
        problem.isHidden = module.templateProblem == nil
        let together = module.fieldsRunTogether
        hint.stringValue =
            together.map { first, second in
                String(
                    localized:
                        "Put a separator such as “ - ” between {\(first)} and {\(second)}, or Treewise can’t tell where one ends."
                )
            } ?? ""
        hint.isHidden = together == nil
    }

    /// Puts the keyboard in the field.
    func takeFocus() {
        window?.makeFirstResponder(pattern.field)
    }

    /// Closes the editor, unless its pattern cannot be read yet.
    private func finish() {
        guard model.modules.first(where: { $0.id == moduleID })?.templateProblem == nil else {
            return
        }
        close()
    }
}
