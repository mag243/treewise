import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The name pattern of a template's folder, shown and edited below the tree (ADR 0101, ADR
/// 0198).
extension TemplateTreeEditor {
    /// Lets the line below the tree change the folder selected.
    func connectNamesLine() {
        namesLine.onRemove = { [weak self] in self?.removeNames() }
        namesLine.onSave = { [weak self] in self?.setPattern($0) }
        namesLine.readReach = { [weak self] in
            guard let id = self?.templateID, let node = self?.selectedNode else { return "" }
            return await FolderTemplatesService.reach(of: id, at: node.path)
        }
    }

    func removeNames() {
        guard let id = templateID, let node = selectedNode else { return }
        Task { await model.removeNames(at: node.path, of: id, undoManager: undoManager) }
    }

    /// Gives the folder selected the pattern `text`. The free add-on's stands for that of the
    /// add-on that plays its part (ADR 0067).
    private func setPattern(_ text: String) {
        guard let id = templateID, let node = selectedNode else { return }
        Task {
            await model.setPattern(
                text, at: node.path, of: id, newAddOn: AddOnDescription.defaultModuleID,
                undoManager: undoManager)
        }
    }
}

/// A folder in a template's tree: its icon, with the mark of a name pattern (ADR 0195) where
/// it has one, and its name, edited in place.
@MainActor
final class TemplateFolderCell: NSTableCellView {
    private let marks = IconMarkViews()

    init(_ tree: FolderTree) {
        super.init(frame: .zero)
        let icon = NSImageView(image: NSImage(named: NSImage.folderName) ?? NSImage())
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: ListMetrics.iconSide).isActive = true
        icon.heightAnchor.constraint(equalToConstant: ListMetrics.iconSide).isActive = true
        let name = NSTextField(string: tree.name)
        name.isBordered = false
        name.drawsBackground = false
        name.isEditable = true
        name.lineBreakMode = .byTruncatingTail
        textField = name
        imageView = icon
        let stack = NSStackView(views: [icon, name])
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        marks.place(on: icon, side: IconMarkViews.rowSide, in: self)
        marks.show(IconMarks(folder: FolderMark(pattern: tree.names?.pattern)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}
