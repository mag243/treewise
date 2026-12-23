import AppKit
import TreewiseCore
import TreewiseUI

/// What is asked before a changed pattern is kept (ADR 0198): Save to Template or Only This
/// Folder, with the folders that change along, or for a folder that came from no template,
/// the same folder in the other years.
@MainActor
enum PatternQuestionSheet {
    /// What the user chose.
    enum Answer {
        /// Keep nothing and rename nothing.
        case cancel
        /// The pattern is this folder's own.
        case onlyHere
        /// Save it to the template or the years checked too.
        case elsewhere
    }

    private static let width: CGFloat = 480
    /// The most folders named one by one.
    private static let mostNamed = 3

    /// Asks on `window`.
    static func ask(_ question: PatternQuestion, on window: NSWindow) async -> Answer {
        await withCheckedContinuation { continuation in
            var sheet: NSWindow?
            let end: @MainActor (Answer) -> Void = { answer in
                guard let shown = sheet else { return }
                sheet = nil
                window.endSheet(shown)
                continuation.resume(returning: answer)
            }
            let content: NSView
            switch question {
            case .template(let model): content = template(model, end: end)
            case .years(let model): content = years(model, end: end)
            }
            let controller = NSViewController()
            controller.view = content
            let made = NSWindow(contentViewController: controller)
            sheet = made
            window.beginSheet(made)
        }
    }

    private static func template(
        _ model: SaveToTemplateModel, end: @escaping @MainActor (Answer) -> Void
    ) -> NSView {
        let name = model.folder.name
        let save = ClosureButton(title: String(localized: "Save to Template")) { end(.elsewhere) }
        save.setAccessibilityIdentifier("savePatternToTemplate")
        return column(
            [
                SheetLayout.title(String(localized: "Save this pattern for the template too?")),
                pattern(model.names),
                choice(
                    String(localized: "Template “\(model.templateName)”"),
                    reach(following: model.following, own: model.own)),
                choice(
                    String(localized: "Only this folder"),
                    String(
                        localized:
                            "“\(name)” gets its own pattern and does not follow the template.")),
                note(String(localized: "No files are renamed in other folders.")),
            ], confirm: save, end: end)
    }

    /// Which folders change along with a template and which keep their own pattern.
    static func reach(following: [FileItem.ID], own: [FileItem.ID]) -> String {
        var text =
            following.isEmpty
            ? String(localized: "No other folder follows it.")
            : String(localized: "Also changes \(named(following)).")
        if !own.isEmpty {
            text +=
                " "
                + (own.count == 1
                    ? String(localized: "\(named(own)) keeps its own pattern.")
                    : String(localized: "\(named(own)) keep their own patterns."))
        }
        return text
    }

    /// The folders by name with the one they are in, as `2025 › Tax`, or how many there are.
    private static func named(_ folders: [FileItem.ID]) -> String {
        guard folders.count <= mostNamed else {
            return String(localized: "\(folders.count) folders")
        }
        return folders.map { folder in
            "“" + folder.rawValue.split(separator: "/").suffix(2).joined(separator: " › ") + "”"
        }.formatted(.list(type: .and))
    }

    private static func years(
        _ model: PatternElsewhereModel, end: @escaping @MainActor (Answer) -> Void
    ) -> NSView {
        let save = ClosureButton(title: "") { end(.elsewhere) }
        save.setAccessibilityIdentifier("savePatternInYears")
        let list = FolderCheckList(
            model.years.map { year in
                FolderCheckList.Row(
                    id: year.id, title: year.label,
                    detail: year.pattern.map(PatternText.coloured))
            },
            checked: model.checked, allTitle: String(localized: "All \(model.years.count) years"))
        let update = {
            let count = model.checked.count
            save.title = String(localized: "Save in \(count) More Years")
            save.isEnabled = count > 0
        }
        list.onChange = { checked in
            model.checked = checked
            update()
        }
        update()
        return column(
            [
                SheetLayout.title(
                    String(localized: "Also save this pattern for “\(model.folder.name)” in:")),
                pattern(model.names), list,
                note(String(localized: "No files are renamed in other folders.")),
            ], confirm: save, end: end)
    }

    private static func column(
        _ views: [NSView], confirm: NSButton, end: @escaping @MainActor (Answer) -> Void
    ) -> NSView {
        let cancel = ClosureButton(title: String(localized: "Cancel")) { end(.cancel) }
        let only = ClosureButton(title: String(localized: "Only This Folder")) { end(.onlyHere) }
        only.setAccessibilityIdentifier("savePatternOnlyHere")
        let buttons = SheetLayout.buttonRow(leading: [cancel], cancel: nil, confirm: confirm)
        cancel.keyEquivalent = "\u{1b}"
        buttons.insertView(only, at: 0, in: .trailing)
        let stack = SheetLayout.column(views + [buttons])
        stack.widthAnchor.constraint(equalToConstant: width).isActive = true
        for view in views + [buttons] {
            view.widthAnchor.constraint(
                equalTo: stack.widthAnchor, constant: -2 * SheetLayout.margin
            ).isActive = true
        }
        return stack
    }

    private static func pattern(_ names: FolderNameSettings) -> NSView {
        let label = NSTextField(
            labelWithAttributedString: PatternText.coloured(names.pattern ?? ""))
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.toolTip = names.pattern
        return label
    }

    private static func choice(_ title: String, _ text: String) -> NSView {
        let name = NSTextField(labelWithString: title)
        name.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let stack = NSStackView(views: [name, note(text)])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        return stack
    }

    private static func note(_ text: String) -> NSTextField {
        let note = NSTextField(wrappingLabelWithString: text)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = width - 2 * SheetLayout.margin
        return note
    }
}
