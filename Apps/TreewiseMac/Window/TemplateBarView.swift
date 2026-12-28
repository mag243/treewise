import AppKit
import TreewiseCore
import TreewiseUI

/// The bar above a folder's list that offers folders to make (ADR 0094, ADR 0097, ADR 0102).
/// In an empty folder, a template's folders: `2027 is empty. Create the folders of 2026 here?`
/// with Create Folders…. In a year's folder that holds items, the folders of the year before
/// it lacks: `2027 lacks 1 folder of 2026.` with Create Folders… and, for the one `{year}`
/// template lacking them, Add to Template. Its close button's menu hides it.
@MainActor
final class TemplateBarView: AccentBar {
    let browser: BrowserState
    let label = NSTextField(labelWithString: "")
    private static let createTitle = String(localized: "Create Folders…")
    private static let addTitle = String(localized: "Add to Template")
    lazy var create = ClosureButton(title: Self.createTitle) { [weak self] in
        self?.createFolders()
    }
    private lazy var addToTemplate = ClosureButton(title: Self.addTitle) { [weak self] in
        self?.addMissingToTemplate()
    }
    /// The lookalike's choices: the name in the most years first, the other, and Add Anyway.
    lazy var firstName = ClosureButton(title: "") { [weak self] in
        self?.renameLookalike(first: true)
    }
    lazy var secondName = ClosureButton(title: "") { [weak self] in
        self?.renameLookalike(first: false)
    }
    lazy var addAnyway = ClosureButton(title: String(localized: "Add Anyway")) { [weak self] in
        self?.addLookalikeAnyway()
    }
    private let close = NSButton()
    private var lookedAt: TemplateBarModel.LookedAt?
    private var followed: (folder: FileItem?, items: [FileItem]) = (nil, [])
    private(set) var shown: TemplateBarModel.Found?

    init(browser: BrowserState) {
        self.browser = browser
        super.init()
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setAccessibilityIdentifier("templateBarText")
        Self.setUpClose(close, target: self, action: #selector(showCloseMenu))
        close.setAccessibilityIdentifier("templateBarClose")
        create.controlSize = .small
        create.setAccessibilityIdentifier("templateBarCreate")
        addToTemplate.controlSize = .small
        addToTemplate.setAccessibilityIdentifier("templateBarAddToTemplate")
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        for (button, id) in [
            (firstName, "templateBarLookalikeFirst"), (secondName, "templateBarLookalikeSecond"),
            (addAnyway, "templateBarAddAnyway"),
        ] {
            button.controlSize = .small
            button.setAccessibilityIdentifier(id)
        }
        setViews(
            [label, spacer, addToTemplate, firstName, secondName, addAnyway, create, close],
            in: .leading)
        setAccessibilityIdentifier("templateBar")
        NotificationCenter.default.addObserver(
            self, selector: #selector(foldersMade), name: FolderTemplateSheet.foldersMade,
            object: nil)
    }

    /// Folders made anywhere, at any depth, may be those the bar offers.
    @objc private func foldersMade() {
        lookAgain()
    }

    /// Looks again what `folder` is offered, when it or what it holds changed.
    func follow(folder: FileItem?, items: [FileItem]) {
        let now = TemplateBarModel.LookedAt(folder: folder, items: items)
        guard now != lookedAt else { return }
        lookedAt = now
        followed = (folder, items)
        guard let folder else { return show(nil) }
        let bar = FolderTemplatesService.bar(for: browser)
        Task {
            let found = await bar.find(in: folder, isEmpty: items.isEmpty)
            guard lookedAt == now else { return }
            show(found)
        }
    }

    /// Looks again at the folder last followed, after the template changed.
    func lookAgain() {
        lookedAt = nil
        follow(folder: followed.folder, items: followed.items)
    }

    func show(_ found: TemplateBarModel.Found?) {
        shown = found
        isHidden = found == nil
        addToTemplate.isHidden = true
        create.isHidden = false
        for button in [firstName, secondName, addAnyway] { button.isHidden = true }
        label.stringValue = found?.finding.text(locale: .autoupdatingCurrent) ?? ""
        switch found?.finding {
        case .missing(let offer): addToTemplate.isHidden = offer.templates.isEmpty
        case .lookalike(let lookalike): show(lookalike)
        case .empty, nil: break
        }
    }

    private func createFolders() {
        guard let shown, let window else { return }
        switch shown.finding {
        case .empty(let offer):
            Task { await createFolders(of: offer, on: window) }
        case .missing(let offer):
            FolderTemplateMenu.presentMissing(
                offer, browser: browser, on: window, undoManager: SharedUndo.manager)
        case .lookalike:
            break
        }
    }

    private func createFolders(of offer: TemplateBarModel.Offer, on window: NSWindow) async {
        guard let tree = await tree(of: offer.source) else { return }
        var templateID: String?
        var yearBefore: FileItem.ID?
        switch offer.source {
        case .template(let template): templateID = template.id
        case .yearBefore(let id): yearBefore = id
        }
        FolderTemplateSheet.present(
            .init(
                title: String(localized: "Create the Folders of \(offer.source.name)"),
                tree: tree, templateID: templateID, place: .filling(offer.folder),
                yearBefore: yearBefore),
            browser: browser, on: window, undoManager: SharedUndo.manager)
    }

    /// The template's tree, or the folder a year before read as one.
    private func tree(of source: TemplateBarRule.Source) async -> FolderTree? {
        switch source {
        case .template(let template):
            template.root
        case .yearBefore(let id):
            await FolderTemplatesService.recognized(id, in: browser.fileSystem)
        }
    }

    /// Add to Template: to the one template, or, with two the year was made from, to the one
    /// chosen in a menu, the one used last first (ADR 0141).
    private func addMissingToTemplate() {
        guard case .missing(let offer) = shown?.finding, let first = offer.templates.first else {
            return
        }
        guard offer.templates.count > 1 else { return add(offer, to: first) }
        let menu = NSMenu()
        for template in offer.templates {
            let name = template.name
            menu.addItem(
                ClosureMenuItem(name, symbol: "folder.badge.gearshape") { [weak self] in
                    self?.add(offer, to: template)
                })
        }
        menu.popUp(
            positioning: nil, at: NSPoint(x: 0, y: addToTemplate.bounds.height), in: addToTemplate)
    }

    private func add(_ offer: TemplateBarModel.MissingOffer, to template: FolderTemplate) {
        Task {
            await FolderTemplatesService.addMissing(
                of: offer, to: template, undoManager: SharedUndo.manager)
            await FolderTemplatesService.bar(for: browser).remember(
                made: offer.folder.id, from: template.id, yearBefore: nil)
            lookAgain()
        }
    }

    @objc private func showCloseMenu() {
        guard let shown else { return }
        let menu = NSMenu()
        for closing in shown.closing {
            menu.addItem(
                ClosureMenuItem(
                    closing.title(locale: .autoupdatingCurrent), symbol: "eye.slash"
                ) { [weak self] in self?.close(shown, closing) })
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: close.bounds.height), in: close)
    }

    private func close(_ found: TemplateBarModel.Found, _ closing: TemplateBarModel.Closing) {
        show(nil)
        let bar = FolderTemplatesService.bar(for: browser)
        Task { await bar.close(found, closing) }
    }
}
