import AppKit
import TreewiseCore
import TreewiseUI

/// The sheet that chooses a folder (ADR 0204): what goes along or the places at the left, the
/// folders at the right with Go to Folder's field over them, and at the foot where to and the
/// buttons.
@MainActor
final class FolderChooserController: NSViewController {
    /// The least the sheet can be made: with two lists, and with places beside one.
    static let leastSending = CGSize(width: 640, height: 420)
    static let leastChoosing = CGSize(width: 480, height: 360)
    private static let leastColumn: CGFloat = 150
    /// The share of the width the left list has at first.
    private static let leftShare: CGFloat = 0.4
    private static let placesShare: CGFloat = 0.32
    /// How firmly the columns hold their widths: above `defaultLow`, at which names ask for
    /// room, and below a drag of the line.
    private static let leftHolding = NSLayoutConstraint.Priority.defaultLow + 10
    private static let rightHolding = NSLayoutConstraint.Priority.defaultLow + 5

    private let model: FolderChooserModel
    private let words: FolderChooser
    private let isSending: Bool
    private let heading: NSTextField
    private let field: ChooserField
    private let folders: ChooserFoldersView
    private let items: ChooserItemsView?
    private let places: ChooserPlacesView?
    private let split = NSSplitView()
    private lazy var results = ChooserResults.make(for: model) { [weak self] in self?.choose() }
    private let target = NSTextField(labelWithString: "")
    private lazy var confirm = ClosureButton(title: words.button) { [weak self] in self?.choose() }
    /// The width the line was placed for; it follows the sheet's until the sheet shows.
    private var placedWidth: CGFloat = 0
    private var hasAppeared = false
    /// Called with the folder chosen, or nil.
    var finish: (FileItem.ID?) -> Void = { _ in }

    init(model: FolderChooserModel, words: FolderChooser) {
        self.model = model
        self.words = words
        isSending = model.sending != nil
        heading = SheetLayout.title(words.title)
        heading.toolTip = words.titleHelp
        field = ChooserField(model: model)
        folders = ChooserFoldersView(model: model, hasPlaces: isSending)
        let from = model.sending.map { ($0.from.rawValue as NSString).lastPathComponent }
        items = from.map { ChooserItemsView(model: model, folderName: $0) }
        places = isSending ? nil : ChooserPlacesView(model: model)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        field.confirm = { [weak self] in self?.choose() }
        field.cancel = { [weak self] in self?.finish(nil) }
        folders.startTyping = { [weak self] in
            guard let self else { return }
            view.window?.makeFirstResponder(field)
        }
        makeSplit()
        let buttons = footer()
        let parts = isSending ? [heading, split, buttons] : [heading, field, split, buttons]
        let stack = SheetLayout.growing(
            parts, full: isSending ? [split, buttons] : [field, split, buttons],
            width: (isSending ? Self.leastSending : Self.leastChoosing).width)
        results.translatesAutoresizingMaskIntoConstraints = false
        stack.addSubview(results)
        NSLayoutConstraint.activate([
            results.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 4),
            results.leadingAnchor.constraint(equalTo: field.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: field.trailingAnchor),
            results.bottomAnchor.constraint(lessThanOrEqualTo: split.bottomAnchor),
        ])
        view = stack
        field.follow()
        results.follow()
        Observing.follow(self) { $0.update() }
    }

    /// The two lists, with a line between them that can be dragged.
    private func makeSplit() {
        split.isVertical = true
        split.dividerStyle = .thin
        var right: [NSView] = [folders]
        if isSending { right = [ChooserList.heading(String(localized: "To")), field, folders] }
        let left: [NSView] = [items, places].compactMap { $0 }
        for (views, isLeft) in [(left, true), (right, false)] {
            let column = NSStackView(views: views)
            column.orientation = .vertical
            column.alignment = .leading
            column.spacing = SheetLayout.spacing / 2
            let room = SheetLayout.spacing
            column.edgeInsets = NSEdgeInsets(
                top: 0, left: isLeft ? 0 : room, bottom: 0, right: isLeft ? room : 0)
            for view in views {
                view.widthAnchor.constraint(equalTo: column.widthAnchor, constant: -room)
                    .isActive = true
            }
            column.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.leastColumn)
                .isActive = true
            split.addArrangedSubview(column)
        }
        // Only the user moves the line: each column holds its width firmer than the names in
        // it ask for theirs, so neither what the lists show nor what the field finds does.
        // A wider sheet gives its room to the folders.
        split.setHoldingPriority(Self.leftHolding, forSubviewAt: 0)
        split.setHoldingPriority(Self.rightHolding, forSubviewAt: 1)
        split.setAccessibilityIdentifier("folderChooserSplit")
    }

    private func footer() -> NSStackView {
        let newFolder = ClosureButton(title: String(localized: "New Folder")) { [folders] in
            folders.makeFolder()
        }
        let cancel = ClosureButton(title: String(localized: "Cancel")) { [weak self] in
            self?.finish(nil)
        }
        target.font = TextStyle.small
        target.textColor = .secondaryLabelColor
        target.lineBreakMode = .byTruncatingMiddle
        target.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        target.setAccessibilityIdentifier("folderChooserTarget")
        confirm.setAccessibilityIdentifier("folderChooserConfirm")
        return SheetLayout.buttonRow(
            leading: [newFolder, target], cancel: cancel, confirm: confirm)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        guard !hasAppeared, split.frame.width != placedWidth else { return }
        placedWidth = split.frame.width
        split.setPosition(
            (split.frame.width * (isSending ? Self.leftShare : Self.placesShare)).rounded(),
            ofDividerAt: 0)
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        hasAppeared = true
        view.window?.makeFirstResponder(field)
    }

    private func update() {
        if let sending = model.sending {
            let count = sending.checked.count
            heading.stringValue =
                sending.mode == .move
                ? String(localized: "Move \(count) Items")
                : String(localized: "Copy \(count) Items")
        }
        folders.isCovered = results.isShown
        places?.isCovered = results.isShown
        items?.update()
        places?.update()
        folders.update()
        target.stringValue = targetText
        target.toolTip = target.stringValue
        confirm.isEnabled = model.canChoose
    }

    /// Where to, or why it cannot be.
    private var targetText: String {
        switch model.problem {
        case .nothingChecked: return String(localized: "Nothing is checked")
        case .alreadyThere:
            return String(localized: "They are here already: choose where to")
        case .intoItself: return String(localized: "A folder cannot go into itself")
        case nil: break
        }
        guard let folder = model.target else { return "" }
        let way = FolderPath.crumbs(of: folder, locations: model.locations).map(\.name)
            .joined(separator: " ▸ ")
        return isSending || words.saysTo ? String(localized: "to \(way)") : way
    }

    private func choose() {
        Task {
            // A path just typed is still being looked up.
            if model.isFieldOpen { _ = await model.field.chosenRow() }
            guard model.canChoose, let folder = model.target else { return }
            finish(folder)
        }
    }
}
