import AppKit
import TreewiseCore

/// A list of folders with a checkbox each and, above more than one, a checkbox for all of
/// them that is mixed while some are checked (ADR 0199). It scrolls, so the buttons of its
/// sheet stay in view.
@MainActor
final class FolderCheckList: NSStackView {
    /// A folder in the list.
    struct Row {
        let id: FileItem.ID
        let title: String
        /// What is said after its name, such as the pattern it has.
        var detail: NSAttributedString?
    }

    private static let rowHeight: CGFloat = 22
    private static let mostRowsShown = 7
    private static let inset: CGFloat = 8

    /// Called with the folders checked after each change.
    var onChange: (Set<FileItem.ID>) -> Void = { _ in }
    private(set) var checked: Set<FileItem.ID>
    private let ids: [FileItem.ID]
    private var boxes: [FileItem.ID: NSButton] = [:]
    private lazy var all = CheckAllBox { [weak self] in self?.setAll($0) }

    /// A list of `rows` with `checked` on; `allTitle` is the title of the one for all.
    init(_ rows: [Row], checked: Set<FileItem.ID>, allTitle: String) {
        ids = rows.map(\.id)
        self.checked = checked
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = SheetLayout.spacing / 2
        if rows.count > 1 {
            all.title = allTitle
            addArrangedSubview(all)
            all.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset).isActive =
                true
        }
        let scroll = scroll(rows)
        addArrangedSubview(scroll)
        scroll.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func scroll(_ rows: [Row]) -> NSScrollView {
        let list = NSStackView(views: rows.map(view(for:)))
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 0
        list.edgeInsets = NSEdgeInsets(
            top: Self.inset / 2, left: Self.inset, bottom: Self.inset / 2, right: Self.inset)
        list.translatesAutoresizingMaskIntoConstraints = false
        for line in list.arrangedSubviews {
            line.widthAnchor.constraint(equalTo: list.widthAnchor, constant: -2 * Self.inset)
                .isActive = true
        }
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(list)
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        scroll.documentView = document
        let height = CGFloat(min(rows.count, Self.mostRowsShown)) * Self.rowHeight + Self.inset
        NSLayoutConstraint.activate([
            scroll.heightAnchor.constraint(equalToConstant: height + 2),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            list.topAnchor.constraint(equalTo: document.topAnchor),
            list.bottomAnchor.constraint(equalTo: document.bottomAnchor),
        ])
        return scroll
    }

    private func view(for row: Row) -> NSView {
        let box = NSButton(checkboxWithTitle: row.title, target: self, action: #selector(changed))
        box.identifier = NSUserInterfaceItemIdentifier(row.id.rawValue)
        boxes[row.id] = box
        var views: [NSView] = [box]
        if let detail = row.detail {
            let label = NSTextField(labelWithAttributedString: detail)
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            label.toolTip = detail.string
            views.append(label)
        }
        // The detail stands at the row's end, so names and details are two columns (ADR 0200).
        let line = NSStackView()
        line.setViews([box], in: .leading)
        line.setViews(Array(views.dropFirst()), in: .trailing)
        line.heightAnchor.constraint(equalToConstant: Self.rowHeight).isActive = true
        return line
    }

    private func update() {
        for (id, box) in boxes { box.state = checked.contains(id) ? .on : .off }
        all.show(checked.count, of: ids.count)
    }

    @objc private func changed(_ box: NSButton) {
        guard let id = box.identifier.map({ FileItem.ID($0.rawValue) }) else { return }
        if box.state == .on { checked.insert(id) } else { checked.remove(id) }
        update()
        onChange(checked)
    }

    private func setAll(_ isOn: Bool) {
        checked = isOn ? Set(ids) : []
        update()
        onChange(checked)
    }
}

extension FolderCheckList.Row {
    /// Grey text after a folder's name.
    @MainActor
    static func note(_ text: String) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: TextStyle.small,
            ])
    }
}
