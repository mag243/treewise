import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The Add-ons tab of Settings (ADR 0070, ADR 0092): every add-on the app has as a card,
/// the selected one open, in a list that fills the tab and is dragged to set the order;
/// below it, in place, the settings for all add-ons and Enter Licence Key…, which serves
/// every paid one (ADR 0071, ADR 0088).
@MainActor
final class AddOnsSettingsTab: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    static let dragType = NSPasteboard.PasteboardType("me.m-domain.treewise.add-on")
    static let spacing: CGFloat = 8
    private static let cardSpacing: CGFloat = 8
    static let groupPadding = NSSize(width: 12, height: 9)
    /// The room between a switch's title and its note.
    static let wordSpacing: CGFloat = 2
    /// The width of the list and the foot, as every list in Settings.
    static let width = SettingsList.width
    /// The room between the list's border and its cards.
    static let listInset: CGFloat = 8
    /// The room between a heading in the list and the card under it.
    static let headingSpacing: CGFloat = 4

    /// The width of a card: the width the list shows, less the same room on either side as
    /// above and below; a scroller takes its room only while there is something to scroll.
    var cardWidth: CGFloat {
        let shown = scroll.contentSize.width > 0 ? scroll.contentSize.width : Self.width
        return shown - 2 * Self.listInset
    }

    let settings: BrowserSettings
    /// The app's licences.
    let licences: LicenceKeeper
    let table = AddOnCardTable()
    private let scroll = NSScrollView()
    private var contextMenu: SettingsListMenu?
    private lazy var enterKey = SettingsForm.button("Enter Licence Key…") { [weak self] in
        guard let self, let window = view.window else { return }
        LicenceKeyEntry.present(
            on: window, keeper: licences, host: AppServices.moduleHost
        ) { [weak self] in self?.started() }
    }
    /// Whether an add-on that asks may read the same folder a year before (ADR 0090).
    lazy var yearBefore = ClosureSwitch(
        label: String(localized: "Also read names in the same folder a year before")
    ) { [settings] in settings.addOns.readsYearBefore = $0 }
    private var reading: [NSView] = []
    var yearBeforeRow = NSView()
    var cacheRow = NSView()
    let rowSeparator: NSBox = {
        let box = NSBox()
        box.boxType = .separator
        // A line of its own height, so the group never stretches it into a tall box.
        box.heightAnchor.constraint(equalToConstant: 1).isActive = true
        box.widthAnchor.constraint(equalToConstant: AddOnsSettingsTab.readingRowWidth).isActive =
            true
        return box
    }()
    /// What add-ons found in contents: how many files, under what kind of values are kept.
    let cacheNote = SettingsList.note("")
    /// Empties what add-ons found in contents, asking nothing: it is only read again.
    lazy var clearCache = SettingsForm.button("Clear") { [weak self] in
        self?.emptyCache()
    }
    /// How many files the cache keeps values of; nil until counted.
    var cachedFiles: Int?
    /// The add-ons with a card: those for names but one that an add-on on replaces, which
    /// follows the switches at once, then those for filing.
    var modules: [AddOnDescription] {
        AddOnsInUse.cards(
            allNames, mayWork: { self.states[$0]?.mayWork ?? true }, preferences: settings.addOns)
            + smartFiling
    }
    /// The add-ons that find where files belong (ADR 0188).
    var smartFiling: [AddOnDescription] = []
    var states: [String: ModuleLicenceState] = [:]
    var shown: [AddOnDescription] = []
    /// The add-on whose card is open; the first when none was chosen.
    var selectedID: String?

    init(settings: BrowserSettings, licences: LicenceKeeper) {
        self.settings = settings
        self.licences = licences
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// The add-ons that propose names, whose order and on or off Settings keeps (ADR 0070).
    var catalog: [String] { modules.filter { $0.proposesNames }.map(\.id) }
    /// Every add-on for names the app has, those hidden as another replaces them included:
    /// what turning one on or off is weighed against (ADR 0161).
    var allNames: [AddOnDescription] = []
    /// The ids of `allNames`.
    var switchCatalog: [String] { allNames.map(\.id) }
    /// The add-ons on that may work, one hidden as another replaces it included: one of
    /// them stays on.
    var working: [String] {
        AddOnsInUse.working(
            allNames, mayWork: { self.states[$0]?.mayWork ?? true }, preferences: settings.addOns)
    }

    /// The add-ons for names in their order, then those for filing.
    private var ordered: [AddOnDescription] {
        settings.addOns.ordered(catalog).compactMap { id in modules.first { $0.id == id } }
            + smartFiling
    }

    override func loadView() {
        let header = SettingsList.heading(String(localized: "Add-ons"))
        enterKey.isHidden = true
        let list = list()
        let stack = NSStackView(views: [header, list] + foot())
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = SettingsList.pane(stack, fillsHeight: true)
        Observing.follow(self) { $0.update() }
        load()
    }

    /// The cards, in a list that takes the height the foot leaves.
    private func list() -> NSView {
        table.addTableColumn(NSTableColumn(identifier: .init("add-on")))
        table.headerView = nil
        table.selectionHighlightStyle = .none
        table.allowsEmptySelection = false
        table.style = .plain
        table.intercellSpacing = NSSize(width: 0, height: Self.cardSpacing)
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.registerForDraggedTypes([Self.dragType])
        table.setAccessibilityLabel(String(localized: "Add-ons"))
        table.canDrag = { [weak self] row, point in self?.cardGrips(row: row, at: point) ?? false }
        contextMenu = SettingsListMenu(for: table) { [weak self] row in
            self?.cardMenuItems(for: row) ?? []
        }
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        // In a border as the other lists of Settings, so it shows where the list ends.
        scroll.borderType = .bezelBorder
        scroll.automaticallyAdjustsContentInsets = false
        // Above and below the cards; beside them, each row keeps the room itself.
        scroll.contentInsets = NSEdgeInsets(
            top: Self.listInset, left: 0, bottom: Self.listInset, right: 0)
        // The table comes last. A scroll view that has no size yet lays out the table it
        // holds when its insets change, and gives it a width below zero.
        scroll.documentView = table
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        scroll.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        scroll.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        return scroll
    }

    /// Reading, with the year before, then the note and Enter Licence Key…, in place.
    private func foot() -> [NSView] {
        let heading = SettingsList.subheading(String(localized: "Reading"))
        reading = [heading, readingGroup()]
        return reading + [bottomRow()]
    }

    /// The notes on dragging and on what add-ons cannot do, beside Enter Licence Key….
    private func bottomRow() -> NSView {
        enterKey.setContentCompressionResistancePriority(.required, for: .horizontal)
        enterKey.setContentHuggingPriority(.required, for: .horizontal)
        let room = Self.width - enterKey.fittingSize.width - Self.spacing
        let notes = NSStackView(views: [
            SettingsList.note(
                String(localized: "Drag to set which add-on goes first."), width: room),
            offlineLine(),
        ])
        notes.orientation = .vertical
        notes.alignment = .leading
        notes.spacing = Self.wordSpacing
        let bottom = NSStackView()
        bottom.setViews([notes], in: .leading)
        bottom.setViews([enterKey], in: .trailing)
        bottom.alignment = .centerY
        bottom.spacing = Self.spacing
        bottom.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        return bottom
    }

    /// The one place in the app that says add-ons stay offline, with the page that says what
    /// each reads and keeps.
    private func offlineLine() -> NSView {
        let line = NSStackView(views: [
            SettingsList.note(String(localized: "Add-ons cannot reach the internet.")),
            LinkButton(String(localized: "Privacy…")) {
                if let page = URL(string: AboutPanel.privacy) { NSWorkspace.shared.open(page) }
            },
        ])
        line.alignment = .firstBaseline
        line.spacing = Self.spacing
        return line
    }

    private func update() {
        yearBefore.state = settings.addOns.readsYearBefore ? .on : .off
        let readsYearBefore = modules.contains(where: \.names.readsYearBefore)
        let readsContents = modules.contains { !$0.names.neededContent.isEmpty }
        for view in reading { view.isHidden = !(readsYearBefore || readsContents) }
        yearBeforeRow.isHidden = !readsYearBefore
        cacheRow.isHidden = !readsContents
        rowSeparator.isHidden = !(readsYearBefore && readsContents)
        showCache()
        shown = ordered
        // The selection is known before the cards are made, so the right one opens.
        let index = shown.firstIndex { $0.id == selectedID } ?? 0
        selectedID = index < shown.count ? shown[index].id : nil
        table.reloadData()
        if index < shown.count {
            table.selectRowIndexes([index], byExtendingSelection: false)
        }
    }

    /// The add-ons, with each paid one's licence. None that another replaces is shown while
    /// that one is on and may work, and the choices made for it go to that one (ADR 0067);
    /// one without a licence or turned off replaces nothing (ADR 0071, ADR 0161).
    func load() {
        let host = AppServices.moduleHost
        let context = licences.context()
        let settings = settings
        Task { [weak self] in
            let all = (try? await host.availableModules()) ?? []
            var found: [String: ModuleLicenceState] = [:]
            for module in all where !module.isFree {
                found[module.id] = try? await host.licenceState(
                    moduleID: module.id, licence: context)
            }
            let mayWork = { (id: String) in found[id]?.mayWork ?? true }
            for module in all where !mayWork(module.id) {
                for replaced in module.names.replaces {
                    settings.addOns.handOver(from: module.id, to: replaced)
                }
            }
            for module in all where mayWork(module.id) && settings.addOns.isOn(module.id) {
                for replaced in module.names.replaces {
                    settings.addOns.handOver(from: replaced, to: module.id)
                }
            }
            guard let self else { return }
            states = found
            allNames = all.filter(\.proposesNames)
            smartFiling = all.filter { $0.smartFiling != nil }
            // A trial started or a key entered here may have filing work.
            SmartFilingService.shared.refresh()
            enterKey.isHidden = found.isEmpty
            cachedFiles = await AppServices.contentValues?.fileCount
            update()
        }
    }

    func move(_ id: String, to index: Int) {
        settings.addOns.move(id, to: index, catalog: catalog)
    }

    /// Scrolls the list so the selected card shows whole, or its top when it is taller
    /// than the list (ADR 0092).
    func revealSelection() {
        let row = table.selectedRow
        guard row >= 0 else { return }
        table.layoutSubtreeIfNeeded()
        let card = table.rect(ofRow: row)
        let clip = scroll.contentView
        let visible = clip.bounds
        guard
            let top = RevealScroll.top(
                card: Double(card.minY)..<Double(card.maxY), visibleTop: Double(visible.minY),
                visibleHeight: Double(visible.height), contentHeight: Double(table.frame.height))
        else { return }
        let origin = NSPoint(x: visible.minX, y: CGFloat(top))
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            clip.setBoundsOrigin(origin)
        } else {
            NSAnimationContext.runAnimationGroup { _ in clip.animator().setBoundsOrigin(origin) }
        }
        scroll.reflectScrolledClipView(clip)
    }
}
