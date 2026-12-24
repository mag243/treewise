import AppKit
import TreewiseCore
import TreewiseUI

/// Go to Folder (ADR 0205): a field that floats over a browser window, in the look of
/// Spotlight, with the folders that fit below it. It takes the keyboard while its window
/// stays the main one, and closes when the keyboard goes elsewhere.
@MainActor
final class GoToFolderPanel: NSPanel, NSTextFieldDelegate, NSWindowDelegate {
    private static let widest: CGFloat = 640
    /// The least room between the panel and the sides of its window.
    private static let sideRoom: CGFloat = 16
    /// How far down the window the panel starts, as a share of the window's height.
    private static let topShare: CGFloat = 0.2
    private static let fieldHeight: CGFloat = 56
    private static let fieldInset: CGFloat = 22
    private static let glassSpacing: CGFloat = 13
    private static let fontSize: CGFloat = 24
    private static let symbolSize: CGFloat = 20
    private static let cornerRadius: CGFloat = 28
    /// The clear room around the glass, which draws its own shadow there from macOS 26: a
    /// window as large as the glass cuts that shadow off square. Before it the window casts
    /// the shadow, and needs no room.
    private static let shadowRoom: CGFloat = {
        if #available(macOS 26, *) { return 40 }
        return 0
    }()
    private static let listInset: CGFloat = 10
    private static let listBottom: CGFloat = 12

    private let model: GoToFolderModel
    /// Called with the folder chosen and whether it opens in a new tab.
    private let open: (FileItem.ID, Bool) -> Void
    private let field = NSTextField()
    private let list = NSStackView()
    private var rowViews: [GoToFolderRowView] = []
    private var shownRows: [GoToFolderModel.Row]?
    private var shownQuery: FolderQuery?
    private var checking: Task<Void, Never>?

    init(model: GoToFolderModel, open: @escaping (FileItem.ID, Bool) -> Void) {
        self.model = model
        self.open = open
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.widest, height: Self.fieldHeight),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = Self.shadowRoom == 0
        animationBehavior = .utilityWindow
        title = String(localized: "Go to Folder")
        setAccessibilityIdentifier("goToFolder")
        delegate = self
        let surface = GlassSurface(
            content: makeContent(), material: .popover, blendingMode: .behindWindow,
            outlined: true)
        surface.cornerRadius = Self.cornerRadius
        surface.translatesAutoresizingMaskIntoConstraints = false
        let around = NSView()
        around.addSubview(surface)
        let room = Self.shadowRoom
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: around.leadingAnchor, constant: room),
            surface.trailingAnchor.constraint(equalTo: around.trailingAnchor, constant: -room),
            surface.topAnchor.constraint(equalTo: around.topAnchor, constant: room),
            surface.bottomAnchor.constraint(equalTo: around.bottomAnchor, constant: -room),
        ])
        contentView = around
    }

    /// A panel without a title bar takes the keyboard only when it says so.
    override var canBecomeKey: Bool { true }

    /// Shows the panel over `window`, with the keyboard in its field.
    func show(over window: NSWindow) {
        let width =
            min(Self.widest, window.frame.width - 2 * Self.sideRoom) + 2 * Self.shadowRoom
        contentView?.widthAnchor.constraint(equalToConstant: width).isActive = true
        window.addChildWindow(self, ordered: .above)
        Observing.follow(self) { $0.showRows() }
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
        checking = Task { [model] in await model.leaveOutGone() }
    }

    override func close() {
        checking?.cancel()
        model.stop()
        parent?.removeChildWindow(self)
        super.close()
    }

    func windowDidResignKey(_ notification: Notification) {
        if isVisible { close() }
    }

    // MARK: Contents

    private func makeContent() -> NSView {
        let symbol = NSImageView(
            image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
                ?? NSImage())
        symbol.symbolConfiguration = .init(pointSize: Self.symbolSize, weight: .medium)
        symbol.contentTintColor = .secondaryLabelColor
        symbol.setContentHuggingPriority(.required, for: .horizontal)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: Self.fontSize)
        field.placeholderString = String(localized: "Go to Folder")
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        field.setAccessibilityIdentifier("goToFolderField")
        field.setAccessibilityLabel(String(localized: "Go to Folder"))
        let top = NSStackView(views: [symbol, field])
        top.spacing = Self.glassSpacing
        top.edgeInsets = NSEdgeInsets(
            top: 0, left: Self.fieldInset, bottom: 0, right: Self.fieldInset)
        top.heightAnchor.constraint(equalToConstant: Self.fieldHeight).isActive = true
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 0
        list.edgeInsets = NSEdgeInsets(
            top: 0, left: Self.listInset, bottom: Self.listBottom, right: Self.listInset)
        list.setAccessibilityIdentifier("goToFolderList")
        let whole = NSStackView(views: [top, list])
        whole.orientation = .vertical
        whole.alignment = .leading
        whole.spacing = 0
        for part in [top, list] {
            part.widthAnchor.constraint(equalTo: whole.widthAnchor).isActive = true
        }
        return whole
    }

    /// Follows the model.
    private func showRows() {
        let (rows, marked) = (model.rows, model.marked)
        if rows != shownRows || model.query != shownQuery || model.foundNothing {
            shownRows = rows
            shownQuery = model.query
            rebuild(rows)
        }
        for (index, view) in rowViews.enumerated() { view.isMarked = index == marked }
    }

    private func rebuild(_ rows: [GoToFolderModel.Row]) {
        rowViews = rows.enumerated().map { index, row in
            GoToFolderRowView(row: row, query: model.query) { [weak self] inTab in
                guard let self, model.rows.indices.contains(index) else { return }
                go(to: model.rows[index].id, inTab: inTab)
            }
        }
        var views: [NSView] = []
        var group: GoToFolderModel.Group?
        for (row, view) in zip(rows, rowViews) {
            if row.group != group, let heading = GoToFolderHeading(row.group) {
                views.append(heading)
            }
            group = row.group
            views.append(view)
        }
        if model.foundNothing {
            let typed = ShortName.text(model.text.trimmingCharacters(in: .whitespaces))
            views = [GoToFolderHeading(text: String(localized: "No folder for “\(typed)”"))]
        }
        list.setViews(views, in: .top)
        list.isHidden = views.isEmpty
        for view in views {
            view.widthAnchor.constraint(
                equalTo: list.widthAnchor, constant: -2 * Self.listInset
            ).isActive = true
        }
        place()
    }

    /// As high as its contents, from the same place down, in the middle of its window.
    private func place() {
        guard let parent, let contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let size = contentView.fittingSize
        let top =
            parent.frame.maxY - (parent.frame.height * Self.topShare).rounded() + Self.shadowRoom
        setFrame(
            NSRect(
                x: (parent.frame.midX - size.width / 2).rounded(), y: top - size.height,
                width: size.width, height: size.height), display: true)
        invalidateShadow()
    }

    // MARK: Keys

    func controlTextDidChange(_ notification: Notification) {
        model.text = field.stringValue
    }

    func control(
        _ control: NSControl, textView: NSTextView, doCommandBy command: Selector
    ) -> Bool {
        switch command {
        case #selector(NSResponder.moveDown(_:)): model.moveMark(by: 1)
        case #selector(NSResponder.moveUp(_:)): model.moveMark(by: -1)
        case #selector(NSResponder.insertNewline(_:)): goToMarked(inTab: false)
        case #selector(NSResponder.cancelOperation(_:)): close()
        default: return false
        }
        return true
    }

    /// ⌘↩ opens the marked folder in a new tab.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == KeyCode.returnKey, modifiers == .command {
            goToMarked(inTab: true)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    private func goToMarked(inTab: Bool) {
        guard let row = model.markedRow else { return }
        go(to: row.id, inTab: inTab)
    }

    private func go(to folder: FileItem.ID, inTab: Bool) {
        close()
        open(folder, inTab)
    }
}
