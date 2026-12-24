import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// What a pattern at the top of the overview asks of the header.
@MainActor
struct AddOnBlockActions {
    /// Starts or stops editing the add-on's pattern.
    var edit: (String?) -> Void
    /// Asks a name to save the add-on's pattern under (ADR 0068).
    var save: (String) -> Void
    /// Offers Enter Licence Key… (ADR 0071).
    var enterKey: () -> Void
    /// Starts an add-on's trial, because the user asked (ADR 0088).
    var startTrial: (String) -> Void
}

/// The pattern of an add-on that is on, at the top of the overview (ADR 0203): the pattern
/// over the whole width with Edit and Patterns beside it, which the field takes the place of
/// while it is edited, and small below it where it comes from. A newer version of its saved
/// pattern shows under that.
@MainActor
final class AddOnBlock: NSStackView {
    private static let rowSpacing: CGFloat = 8
    private static let captionSpacing: CGFloat = 3

    let moduleID: String
    private let model: NameReviewModel
    private let actions: AddOnBlockActions
    private let row = NSStackView()
    private let pattern = NSTextField(labelWithString: "")
    private lazy var caption = AddOnCaption(model: model, actions: actions)
    private lazy var patterns = PatternsMenuMaker(model: model, moduleID: moduleID)
        .menu(save: actions.save)
    private lazy var editButton = ClosureButton(title: String(localized: "Edit")) { [weak self] in
        self?.startEditing()
    }
    private var editor: AddOnPatternEditor?
    private var newer: NSView?

    init(moduleID: String, model: NameReviewModel, actions: AddOnBlockActions) {
        self.moduleID = moduleID
        self.model = model
        self.actions = actions
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = Self.captionSpacing
        pattern.lineBreakMode = .byTruncatingTail
        pattern.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pattern.setContentHuggingPriority(.defaultLow, for: .horizontal)
        pattern.setAccessibilityIdentifier("reviewPattern")
        pattern.addGestureRecognizer(
            NSClickGestureRecognizer(target: self, action: #selector(startEditing)))
        editButton.controlSize = .small
        editButton.font = TextStyle.small
        editButton.setAccessibilityIdentifier("patternEdit")
        row.spacing = Self.rowSpacing
        row.alignment = .firstBaseline
        row.setViews([pattern, editButton, patterns], in: .leading)
        for view in [row, caption] {
            addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows the add-on as the review has it now; `isEditing` whether its pattern is edited,
    /// and `isFirst` whether it is the first shown, which tells what is about them all.
    func show(_ module: NameReviewModule, isEditing: Bool, isFirst: Bool) {
        pattern.attributedStringValue = PatternText.coloured(module.templateText)
        pattern.toolTip = module.templateText
        row.isHidden = isEditing
        showEditor(module, isEditing: isEditing)
        caption.show(module, isFirst: isFirst)
        newer?.removeFromSuperview()
        newer = nil
        if let pattern = model.newerSavedPattern(for: module.id) {
            let view = NewerPatternVersion.view(model: model, pattern: pattern, moduleID: module.id)
            addArrangedSubview(view)
            newer = view
        }
    }

    @objc private func startEditing() {
        actions.edit(moduleID)
        editor?.takeFocus()
    }

    private func showEditor(_ module: NameReviewModule, isEditing: Bool) {
        guard isEditing else {
            editor?.removeFromSuperview()
            editor = nil
            return
        }
        if let editor {
            editor.show(module)
            return
        }
        let editor = AddOnPatternEditor(module: module, model: model) { [actions] in
            actions.edit(nil)
        }
        insertArrangedSubview(editor, at: 0)
        editor.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        self.editor = editor
    }
}
