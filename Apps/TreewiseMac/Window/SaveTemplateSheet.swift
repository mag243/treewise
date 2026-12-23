import AppKit
import TreewiseCore
import TreewiseUI

/// Save Folder Structure as Template… (ADR 0091, ADR 0095, ADR 0099, ADR 0160): reads the
/// folder's tree, writes its years as `{year}` and its months, quarters and halves as
/// repeating folders, and asks for a name in a sheet that shows what is saved. A name
/// another template has asks to replace it.
@MainActor
enum SaveTemplateSheet {
    /// Shows the sheet for `folder` on `window`.
    static func present(for folder: FileItem, browser: BrowserState, on window: NSWindow) {
        Task {
            guard let template = await read(folder, browser: browser, window: window) else {
                return
            }
            let followed = await FolderTemplatesService.bar(for: browser).templates(
                madeFrom: folder.id
            ).first
            show(template, for: folder, followed: followed, browser: browser, on: window)
        }
    }

    private static func show(
        _ template: FolderTree, for folder: FileItem, followed: FolderTemplate?,
        browser: BrowserState, on window: NSWindow
    ) {
        let sheet = SaveTemplateSheetController(
            tree: template, proposedName: FolderTemplatesModel.proposedName(for: folder),
            folderName: folder.name, followed: followed?.name)
        let sheetWindow = NSWindow(contentViewController: sheet)
        sheet.finish = { [weak window, weak sheetWindow, weak sheet] name in
            guard let window, let sheetWindow else { return }
            let follows = sheet?.follows == true
            window.endSheet(sheetWindow)
            guard let name else { return }
            save(template, as: name, on: window) {
                guard follows, let saved = FolderTemplatesService.templates.template(named: name)
                else { return }
                await link(folder, to: saved, browser: browser)
            }
        }
        window.beginSheet(sheetWindow)
    }

    /// The folder's tree as a template, with the fields Treewise recognizes in it, or nil
    /// after saying why there is none (ADR 0160).
    private static func read(_ folder: FileItem, browser: BrowserState, window: NSWindow) async
        -> FolderTree?
    {
        do {
            let tree = try await FolderTemplatesService.tree(
                of: folder, in: browser.fileSystem)
            let template = FolderStructureRecognizer.template(
                of: tree, yearAbove: YearFolders.year(of: folder.id))
            try template.checkTemplate()
            return template
        } catch let problem as FolderTree.Problem {
            tell(TemplateProblemText.text(for: problem), on: window)
            return nil
        } catch {}
        tell(String(localized: "The folder’s structure could not be read."), on: window)
        return nil
    }

    /// The folder follows the template saved from it (ADR 0199).
    private static func link(
        _ folder: FileItem, to template: FolderTemplate, browser: BrowserState
    ) async {
        await FolderTemplatesService.bar(for: browser).remember(
            made: folder.id, from: template.id, yearBefore: nil)
        await AppServices.folderSettings.dropCopies(of: [template])
        FolderTemplatesService.linksChanged()
    }

    private static func save(
        _ tree: FolderTree, as name: String, on window: NSWindow,
        then link: @escaping @MainActor () async -> Void
    ) {
        let templates = FolderTemplatesService.templates
        guard templates.template(named: name) != nil else {
            Task {
                await templates.save(tree, as: name)
                await link()
            }
            return
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "A template named “\(name)” already exists.")
        alert.informativeText = String(localized: "Replace it with this folder’s structure?")
        alert.addButton(withTitle: String(localized: "Replace"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            Task {
                await templates.save(tree, as: name)
                await link()
            }
        }
    }

    private static func tell(_ message: String, on window: NSWindow) {
        let alert = NSAlert()
        alert.messageText = String(localized: "The folder cannot be saved as a template")
        alert.informativeText = message
        alert.beginSheetModal(for: window)
    }
}

/// The sheet: the name, the tree saved, and Cancel and Save.
@MainActor
private final class SaveTemplateSheetController: NSViewController, NSTextFieldDelegate {
    private static let width: CGFloat = 470
    private static let treeHeight: CGFloat = 220

    private let tree: FolderTree
    private let name = NSTextField()
    private let follow: NSButton
    private let followed: String?
    /// Whether the folder is to follow the template saved.
    var follows: Bool { follow.state == .on }
    private lazy var save = ClosureButton(title: String(localized: "Save")) { [weak self] in
        guard let self else { return }
        finish(name.stringValue.trimmingCharacters(in: .whitespaces))
    }
    /// Called with the name to save under, or nil on Cancel.
    var finish: (String?) -> Void = { _ in }

    init(tree: FolderTree, proposedName: String, folderName: String, followed: String?) {
        self.tree = tree
        self.followed = followed
        follow = NSButton(
            checkboxWithTitle: String(localized: "“\(folderName)” follows this template"),
            target: nil, action: nil)
        // One that follows another template keeps doing so unless the user says otherwise.
        follow.state = followed == nil ? .on : .off
        follow.setAccessibilityIdentifier("folderFollowsTemplate")
        super.init(nibName: nil, bundle: nil)
        name.stringValue = proposedName
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let title = NSTextField(
            labelWithString: String(localized: "Save Folder Structure as Template"))
        title.font = .preferredFont(forTextStyle: .headline)
        let explanation = NSTextField(
            labelWithString: String(
                localized: "The folders in it, at every depth. Files are not saved."))
        explanation.textColor = .secondaryLabelColor
        name.delegate = self
        name.setAccessibilityIdentifier("templateName")
        name.widthAnchor.constraint(equalToConstant: Self.width / 2).isActive = true
        let nameRow = NSStackView(views: [
            NSTextField(labelWithString: String(localized: "Name:")), name,
        ])
        let list = TemplateTreeList(height: Self.treeHeight)
        list.rows = TemplateTreeList.rows(of: tree)
        let count = TemplateTreeList.rows(of: tree).count
        let summary = NSTextField(
            wrappingLabelWithString: tree.hasYear
                ? String(
                    localized:
                        "\(count) folders. {year} stands for the year, so the template makes any year’s folders."
                )
                : String(localized: "\(count) folders."))
        summary.textColor = .secondaryLabelColor
        summary.preferredMaxLayoutWidth = Self.width - 2 * SheetLayout.margin
        let stack = NSStackView(
            views: [title, explanation, nameRow, list, summary] + followRows() + [buttons()])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = SheetLayout.spacing
        stack.edgeInsets = SheetLayout.insets
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        list.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * SheetLayout.margin)
            .isActive = true
        view = stack
        updateSave()
    }

    /// The checkbox that lets the folder follow the template, with the one it follows now.
    private func followRows() -> [NSView] {
        var following: [NSView] = [follow]
        if let followed {
            let instead = NSTextField(
                labelWithString: String(localized: "It follows “\(followed)” now."))
            instead.textColor = .secondaryLabelColor
            following.append(instead)
        }
        return following
    }

    private func buttons() -> NSView {
        let cancel = ClosureButton(title: String(localized: "Cancel")) { [weak self] in
            self?.finish(nil)
        }
        let row = SheetLayout.buttonRow(cancel: cancel, confirm: save)
        row.widthAnchor.constraint(equalToConstant: Self.width - 2 * SheetLayout.margin).isActive =
            true
        return row
    }

    func controlTextDidChange(_ notification: Notification) {
        updateSave()
    }

    private func updateSave() {
        save.isEnabled = !name.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
