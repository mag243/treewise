import AppKit
import TreewiseCore
import TreewiseUI

/// One file in the overview's list: two lines, the original above the new name, in one
/// size and starting at one place, so differences stand out. A name that already fits
/// shows once, as it asks nothing of the user. The selected row edits its name in the
/// window's one name field, and offers its other options and Skip. A name wider than the
/// row leaves it goes on to a next line, and the row is as high as its names need: the
/// row places its parts itself, by `NameReviewRowLayout`, which the list measures it by.
/// It draws from a `NameReviewRowLook` alone, and only the parts that changed.
@MainActor
final class NameReviewRowView: NSView {
    private static let fittingIconSize: CGFloat = 16
    private static let skippedAlpha: CGFloat = 0.5

    let id: FileItem.ID
    let model: NameReviewModel
    private let nameField: NameReviewField
    private let sizer: NameReviewRowSizer
    private var approval: NSView?
    private let icon = NSImageView()
    private var iconSide = NameReviewRowLayout.iconSize
    private let original = NSTextField(wrappingLabelWithString: "")
    private let newName = NSTextField(wrappingLabelWithString: "")
    /// What shows under the original name: `newName`, the name field, or nothing.
    private var shownNewName: NSView?
    private let side = NameReviewRowSide.makeStack()
    private var look: NameReviewRowLook?

    /// A row for `id`, which edits its name in `nameField` while selected, and is laid
    /// out by `sizer`, as the list measures it.
    init(
        id: FileItem.ID, model: NameReviewModel, nameField: NameReviewField,
        sizer: NameReviewRowSizer
    ) {
        self.id = id
        self.model = model
        self.nameField = nameField
        self.sizer = sizer
        super.init(frame: .zero)
        original.textColor = .secondaryLabelColor
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.image = ItemIcon.image(for: id)
        for view in [icon, original, side] { addSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    /// Places the row's parts at the width the list gives it, by the calculation the list
    /// got the row's height from, so the names have the room they need.
    override func layout() {
        super.layout()
        guard let look else { return }
        let layout = sizer.layout(of: look.content, id: id, width: bounds.width)
        let height = bounds.height
        if let approval {
            let size = approval.fittingSize
            let start = ((NameReviewRowLayout.approvalWidth - size.width) / 2).rounded()
            approval.frame = NameReviewRowLayout.centred(size, at: start, inRowOfHeight: height)
        }
        let inset = ((NameReviewRowLayout.iconSize - iconSide) / 2).rounded()
        icon.frame = NameReviewRowLayout.centred(
            NSSize(width: iconSide, height: iconSide),
            at: NameReviewRowLayout.approvalWidth + NameReviewRowLayout.spacing + inset,
            inRowOfHeight: height)
        let names = layout.nameFrames(inRowOfHeight: height)
        original.frame = names[0]
        if names.count > 1 { shownNewName?.frame = names[1] }
        side.frame = layout.sideFrame(inRowOfHeight: height)
    }

    /// Shows the row as `look` has it; nothing where it shows that already, and of its
    /// approval and its side only what changed, so their controls stay as they are.
    func show(_ look: NameReviewRowLook) {
        let old = self.look
        guard look != old else { return }
        self.look = look
        alphaValue = look.isSkipped ? Self.skippedAlpha : 1
        if look.approval != old?.approval { showApproval(look.approval) }
        iconSide = look.restsFitting ? Self.fittingIconSize : NameReviewRowLayout.iconSize
        original.stringValue = look.content.original
        if look.content.newName != old?.content.newName || look.field != old?.field
            || look.isConflicting != old?.isConflicting || look.dateFromFile != old?.dateFromFile
        {
            showNewName(look)
        }
        if look.content.side != old?.content.side {
            side.setViews(look.content.side.views(id: id, model: model), in: .leading)
            // Its size at once: a stack without room for its views has constraints that
            // clash.
            side.setFrameSize(sizer.sideSize(look.content.side, id: id))
        }
        needsLayout = true
    }

    // MARK: - Approval

    private func showApproval(_ shown: NameReviewRowLook.Approval) {
        approval?.removeFromSuperview()
        approval = nil
        let view: NSView
        switch shown {
        case .none:
            return
        case .fits:
            let check = NSImageView(
                image: NSImage(
                    systemSymbolName: "checkmark",
                    accessibilityDescription: String(localized: "Already fits")) ?? NSImage())
            check.contentTintColor = .systemGreen
            check.toolTip = String(localized: "Already fits")
            view = check
        case .box(let isOn):
            let model = model
            let id = id
            let box = ClosureCheckbox(title: "") { approved in
                if approved { model.approve(id) } else { model.undecide(id) }
            }
            box.setAccessibilityLabel(String(localized: "Approve"))
            box.state = isOn ? .on : .off
            view = box
        }
        // Before the icon, as the row reads.
        addSubview(view, positioned: .below, relativeTo: icon)
        approval = view
    }

    // MARK: - The new name

    /// Puts what the row shows under the original name in its place, after it.
    private func showNewName(_ look: NameReviewRowLook) {
        let view: NSView?
        switch look.content.newName {
        case .none:
            view = nil
        case .field(let name):
            showField(name, look)
            view = nameField.field
        case .name(let name):
            newName.attributedStringValue = marked(name, dateFromFile: look.dateFromFile)
            newName.textColor = look.isConflicting ? Tint.problem : .labelColor
            view = newName
        case .empty(let words):
            newName.attributedStringValue = NSAttributedString(
                string: words,
                attributes: [
                    .font: NameRowTextMeasure.font(.empty),
                    .foregroundColor: NSColor.tertiaryLabelColor,
                ])
            view = newName
        }
        // The one name field moves to the row that is selected: a row only lets go of
        // what it still holds.
        if let old = shownNewName, old !== view, old.superview === self {
            old.removeFromSuperview()
        }
        if let view, view.superview !== self {
            addSubview(view, positioned: .above, relativeTo: original)
        }
        shownNewName = view
    }

    private func showField(_ name: String, _ look: NameReviewRowLook) {
        nameField.show(
            name, placeholder: look.field?.placeholder ?? "",
            marks: (look.field?.marks ?? []).map {
                ColoredRange(range: NSRange($0.range, in: name), colorIndex: $0.colorIndex)
            },
            lookMarks: lookMarks(in: name, dateFromFile: look.dateFromFile))
        let model = model
        let id = id
        nameField.onChange = { model.edit(id, to: $0) }
        nameField.onFinish = { model.finishEditing(id) }
        nameField.onStep =
            look.field?.steps == true
            ? { direction in
                model.step(id, by: direction)
                return model.session?.entry(id)?.currentName
            } : nil
    }

    /// The gap, or the date of a name whose date needs a look.
    private func lookMarks(in name: String, dateFromFile: Bool) -> [ColoredRange] {
        guard let mark = NameReviewLook.mark(in: name, dateFromFile: dateFromFile) else {
            return []
        }
        let range = NSRange(mark.range, in: name)
        switch mark.kind {
        case .gap: return [ColoredRange(range: range, tint: .gap)]
        case .dateToCheck: return [ColoredRange(range: range, tint: .dateToCheck)]
        }
    }

    /// Colours a gap, and the date of a name whose date needs a look.
    private func marked(_ name: String, dateFromFile: Bool) -> NSAttributedString {
        let text = NSMutableAttributedString(
            string: name, attributes: [.font: NameRowTextMeasure.font(.newName)])
        for mark in lookMarks(in: name, dateFromFile: dateFromFile) {
            text.addAttribute(.backgroundColor, value: mark.color, range: mark.range)
        }
        return text
    }
}
