import AppKit
import TreewiseCore
import TreewiseUI

/// Follow Template on a folder (ADR 0199): which folders in it get the template's pattern and
/// which keep their own, what it lacks, and the folders beside it that fit too.
@MainActor
enum FollowTemplateSheet {
    private static let width: CGFloat = 480

    /// Opens the sheet for `folder` and `template` on `window`.
    static func present(
        _ template: FolderTemplate, for folder: FileItem, browser: BrowserState,
        on window: NSWindow
    ) async {
        guard
            let model = await FollowTemplateModel.make(
                for: folder, template: template, links: FolderTemplatesService.links(for: browser))
        else {
            let alert = NSAlert()
            alert.messageText = String(localized: "The folder’s structure could not be read.")
            alert.beginSheetModal(for: window) { _ in }
            return
        }
        let controller = NSViewController()
        let sheet = NSWindow()
        let end: @MainActor (Bool) -> Void = { [weak window, weak sheet] follows in
            guard let window, let sheet else { return }
            window.endSheet(sheet)
            guard follows else { return }
            Task {
                await model.follow(
                    settings: AppServices.folderSettings, undoManager: SharedUndo.manager)
                FolderTemplatesService.linksChanged()
            }
        }
        controller.view = content(model, end: end)
        sheet.contentViewController = controller
        window.beginSheet(sheet) { _ in }
    }

    private static func content(
        _ model: FollowTemplateModel, end: @escaping @MainActor (Bool) -> Void
    ) -> NSView {
        let follow = ClosureButton(title: String(localized: "Follow Template")) { end(true) }
        follow.setAccessibilityIdentifier("followTemplate")
        var views = explanation(of: model)
        if let list = list(
            model.beside, title: String(localized: "Folders beside it that fit too:"))
        {
            views += list.views
            list.list.onChange = { checked in
                model.beside.checked = checked
                follow.title =
                    checked.isEmpty
                    ? String(localized: "Follow Template")
                    : String(localized: "Follow for \(checked.count + 1) Folders")
            }
        }
        let cancel = ClosureButton(title: String(localized: "Cancel")) { end(false) }
        let stack = SheetLayout.column(
            views + [
                note(String(localized: "No files are renamed.")),
                SheetLayout.buttonRow(cancel: cancel, confirm: follow),
            ])
        stack.widthAnchor.constraint(equalToConstant: width).isActive = true
        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(
                equalTo: stack.widthAnchor, constant: -2 * SheetLayout.margin
            ).isActive = true
        }
        return stack
    }

    /// What following changes for the folder and what it lacks.
    private static func explanation(of model: FollowTemplateModel) -> [NSView] {
        var views: [NSView] = [
            SheetLayout.title(
                String(
                    localized: "Let “\(model.folder.name)” follow “\(model.template.name)”?")),
            note(effect(of: model)),
        ]
        if !model.lacking.isEmpty {
            let names = model.lacking.map { "“\($0.joined(separator: " › "))”" }
                .formatted(.list(type: .and))
            views.append(
                note(String(localized: "It does not have \(names). No folder is made.")))
        }
        if let followed = model.followed {
            views.append(
                note(String(localized: "It follows “\(followed.name)” now, and stops doing so.")))
        }
        return views
    }

    /// The folders that fit under `title`, or nil when there are none.
    static func list(_ folders: FoldersThatFit, title: String) -> (
        views: [NSView], list: FolderCheckList
    )? {
        guard !folders.places.isEmpty else { return nil }
        let list = FolderCheckList(
            folders.places.map { place in
                let own = place.keepingOwn.map { "“\($0)”" }.formatted(.list(type: .and))
                return FolderCheckList.Row(
                    id: place.id, title: place.name,
                    detail: place.keepingOwn.isEmpty
                        ? nil
                        : FolderCheckList.Row.note(
                            String(localized: "Own pattern stays: \(own)")))
            },
            checked: folders.checked,
            allTitle: String(localized: "All \(folders.places.count) folders"))
        return ([NSTextField(labelWithString: title), list], list)
    }

    private static func effect(of model: FollowTemplateModel) -> String {
        func names(_ folders: [String]) -> String {
            folders.map { "“\($0)”" }.formatted(.list(type: .and))
        }
        var parts: [String] = []
        if !model.getting.isEmpty {
            parts.append(
                String(localized: "The template’s pattern goes to \(names(model.getting))."))
        }
        if !model.keepingOwn.isEmpty {
            parts.append(
                String(localized: "Own pattern stays: \(names(model.keepingOwn))") + ".")
        }
        parts.append(
            String(localized: "When the template’s patterns change, this folder changes along."))
        return parts.joined(separator: " ")
    }

    private static func note(_ text: String) -> NSTextField {
        let note = NSTextField(wrappingLabelWithString: text)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = width - 2 * SheetLayout.margin
        return note
    }
}
