import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI
import UniformTypeIdentifiers

/// One add-on in Settings' Add-ons tab, as a card (ADR 0092): a header with its icon, name,
/// what it reads and for which files, its licence as a badge and an on/off switch; and,
/// when it is the selected card, a body with its summary, what it recognizes, its trial
/// or purchase, and On in new folders.
@MainActor
final class AddOnCardView: NSView {
    /// What the card's controls do.
    struct Actions {
        let turnOn: @MainActor (Bool) -> Void
        let turnOnInNewFolders: @MainActor (Bool) -> Void
        let startTrial: @MainActor () -> Void
    }

    static let padding = NSSize(width: 12, height: 9)
    private static let iconSize: CGFloat = 26
    private static let iconRadius: CGFloat = 6
    private static let iconInset: CGFloat = 4
    private static let headerSpacing: CGFloat = 10
    private static let bodySpacing: CGFloat = 8
    private static let selectedEdge: CGFloat = 2
    private static let edge = AddOnCardStyle.edge
    /// The room between a card's title and the line under it.
    private static let titleSpacing: CGFloat = 1
    /// The body starts under the name, past the icon.
    private static var bodyIndent: CGFloat { iconSize + headerSpacing }
    static let addOnSymbol = "puzzlepiece.extension.fill"
    /// The grip the icon turns into on a card that can be dragged, as the overview's
    /// (ADR 0065, ADR 0106).
    static let gripSymbol = "line.3.horizontal"

    /// The icon's symbol, which shows the grip while the pointer is on a card that can be
    /// dragged.
    let symbol = NSImageView()
    /// The header, where the card is taken to be dragged, and its switch, which is clicked.
    weak var headerView: NSView?
    weak var switchView: NSView?

    let module: AddOnDescription
    private let card: AddOnCard
    private let licence: ModuleLicenceState?
    private let actions: Actions

    /// Builds the card at `width`, open when `isSelected`.
    init(
        module: AddOnDescription, card: AddOnCard, licence: ModuleLicenceState?,
        isSelected: Bool, isOnInNewFolders: Bool, width: CGFloat, actions: Actions
    ) {
        self.module = module
        self.card = card
        self.licence = licence
        self.actions = actions
        super.init(frame: .zero)
        let edge = isSelected ? Self.selectedEdge : Self.edge
        let box = AddOnCardStyle.group(
            fill: AddOnCardStyle.cardFill,
            border: isSelected ? .controlAccentColor : .separatorColor,
            radius: AddOnCardStyle.cardRadius, borderWidth: edge)
        box.contentViewMargins = Self.padding
        // The edge takes its width from the card's inside, beside the padding.
        let inner = width - 2 * (Self.padding.width + edge)
        let header = header()
        headerView = header
        Self.prefer(header.widthAnchor.constraint(equalToConstant: inner))
        var rows: [NSView] = [header]
        if isSelected {
            rows.append(body(isOnInNewFolders: isOnInNewFolders, width: inner - Self.bodyIndent))
        }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        // An open card's body stands apart from its header, with a line between them.
        stack.spacing = isSelected ? 2 * Self.bodySpacing + 1 : Self.bodySpacing
        Self.fill(box.contentView, with: stack)
        Self.fill(self, with: box)
        if isSelected { addSeparator(below: header) }
        Self.prefer(widthAnchor.constraint(equalToConstant: width))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(NameReviewText.name(of: module))
        if module.proposesNames {
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero,
                    options: [
                        .mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways,
                        .inVisibleRect,
                    ], owner: self))
        }
    }

    /// The line between an open card's header and its body, from edge to edge of the card,
    /// as in the prototype.
    private func addSeparator(below header: NSView) {
        let line = NSBox()
        line.boxType = .separator
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.topAnchor.constraint(equalTo: header.bottomAnchor, constant: Self.bodySpacing),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// The add-on symbol on a tile of the accent colour: an add-on has no icon of its own.
    /// On a card that can be dragged, it says so as a tooltip and as a grip on hover.
    private func icon() -> NSView {
        let icon = AddOnCardStyle.group(
            fill: .controlAccentColor, border: .clear, radius: Self.iconRadius)
        show(Self.addOnSymbol)
        symbol.contentTintColor = .white
        Self.fill(icon.contentView, with: symbol, inset: Self.iconInset)
        icon.widthAnchor.constraint(equalToConstant: Self.iconSize).isActive = true
        icon.heightAnchor.constraint(equalToConstant: Self.iconSize).isActive = true
        if module.proposesNames {
            icon.toolTip = String(localized: "Drag to change the order of the add-ons")
        }
        return icon
    }

    private func header() -> NSView {
        let name = NSTextField(labelWithString: NameReviewText.name(of: module))
        name.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let reads = Self.caption(Self.subtitle(module))
        let titles = NSStackView(views: [name, reads])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = Self.titleSpacing
        titles.setContentHuggingPriority(.defaultLow, for: .horizontal)
        var views: [NSView] = [icon(), titles]
        if let badge = badge() { views.append(badge) }
        let toggle = card.showsSwitch ? control() : nil
        switchView = toggle
        // The name at the leading edge, the badge and the switch at the trailing one.
        let header = NSStackView()
        header.setViews(Array(views.prefix(2)), in: .leading)
        header.setViews(Array(views.dropFirst(2)) + [toggle].compactMap { $0 }, in: .trailing)
        header.spacing = Self.headerSpacing
        header.alignment = .centerY
        return header
    }

    /// The add-on's on/off switch; for the last add-on on that may work, which stays on
    /// (ADR 0070), the words Always on in its place, so no switch is there that cannot move.
    private func control() -> NSView {
        if card.isOn, !card.canSwitch {
            let always = Self.caption(String(localized: "Always on"))
            always.toolTip = String(localized: "At least one add-on stays on")
            return always
        }
        let toggle = ClosureSwitch(label: NameReviewText.name(of: module), change: actions.turnOn)
        toggle.state = card.isOn ? .on : .off
        toggle.isEnabled = card.canSwitch
        return toggle
    }

    /// Free for a free add-on, Beta for one in beta without a licence (ADR 0197), a paid
    /// one's licence; none for a paid one whose licence
    /// could not be read.
    private func badge() -> NSView? {
        let text: String
        if module.isFree {
            text = String(localized: "Free")
        } else if card.tone == .beta {
            text = String(localized: "Beta")
        } else if let licence {
            text = LicenceText.state(licence)
        } else {
            return nil
        }
        let label = Self.caption(text)
        let color = AddOnCardStyle.color(of: card.tone)
        label.textColor = color
        label.font = .systemFont(
            ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .semibold)
        return AddOnCardStyle.pill(label, color: color)
    }

    private func body(isOnInNewFolders: Bool, width: CGFloat) -> NSView {
        var views: [NSView] = []
        if let summary = module.summary(preferring: Locale.preferredLanguages) {
            let line = NSTextField(wrappingLabelWithString: summary)
            line.preferredMaxLayoutWidth = width
            views.append(line)
        }
        if module.isBeta { views.append(AddOnCardStyle.betaNote(card.tone, width: width)) }
        // What it finds in a folder's names tells add-ons apart (ADR 0088).
        if !module.recognizes.isEmpty {
            views.append(Self.caption(String(localized: "Recognizes")))
            let fields = module.recognizes.map {
                RecognizedField($0, today: Date(), calendar: .current)
            }
            views.append(RecognizedFieldsView(fields, width: width))
            views.append(AddOnCardStyle.legend(of: fields))
        }
        if let offer = Self.offer(module, licence: licence, startTrial: actions.startTrial) {
            views.append(offer)
        }
        if let newFolders = newFoldersRow(isOn: isOnInNewFolders) { views.append(newFolders) }
        let body = NSStackView(views: views)
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = Self.bodySpacing
        body.edgeInsets = NSEdgeInsets(top: 0, left: Self.bodyIndent, bottom: 0, right: 0)
        return body
    }

    /// On in new folders with its switch; for the last add-on on there, which stays on
    /// (ADR 0070), the words Always on in new folders in its place (ADR 0092); nil for an
    /// add-on that may not work, for the only one that may, and for one not for names.
    private func newFoldersRow(isOn isOnInNewFolders: Bool) -> NSView? {
        guard card.offersNewFolders else { return nil }
        if card.isOn, !card.newFoldersCanSwitch {
            let always = Self.caption(String(localized: "Always on in new folders"))
            always.toolTip = String(localized: "At least one add-on stays on in new folders")
            return always
        }
        let newFolders = ClosureSwitch(
            label: String(localized: "On in new folders"), change: actions.turnOnInNewFolders)
        newFolders.state = card.isOn && isOnInNewFolders ? .on : .off
        newFolders.isEnabled = card.newFoldersCanSwitch
        let label = NSTextField(labelWithString: String(localized: "On in new folders"))
        return NSStackView(views: [newFolders, label])
    }

    /// Try for 14 Days before a paid add-on was tried, and Buy… where it is sold without a
    /// licence (ADR 0071, ADR 0088); nil when neither applies.
    private static func offer(
        _ module: AddOnDescription, licence: ModuleLicenceState?,
        startTrial: @escaping @MainActor () -> Void
    ) -> NSView? {
        guard let licence else { return nil }
        var buttons: [NSView] = []
        if licence == .notTried {
            buttons.append(
                ClosureButton(title: TrialText.tryIt, run: startTrial))
        }
        let isLicensed = if case .licensed = licence { true } else { false }
        if !isLicensed, module.purchaseURL != nil {
            buttons.append(
                ClosureButton(title: String(localized: "Buy…")) { LicenceText.buy(module) })
        }
        for case let button as NSButton in buttons { button.controlSize = .small }
        return buttons.isEmpty ? nil : NSStackView(views: buttons)
    }

    /// Activates a width the card would like, below the width the list's column gives it,
    /// which wins when the two differ by a scroll bar or a rounding.
    private static func prefer(_ width: NSLayoutConstraint) {
        width.priority = .init(NSLayoutConstraint.Priority.required.rawValue - 1)
        width.isActive = true
    }

    private static func fill(_ container: NSView?, with view: NSView, inset: CGFloat = 0) {
        guard let container else { return }
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: inset),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -inset),
            view.topAnchor.constraint(equalTo: container.topAnchor, constant: inset),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -inset),
        ])
    }

    private static func caption(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        return label
    }

    /// What the add-on reads and what for, under its name.
    static func subtitle(_ module: AddOnDescription) -> String {
        switch module.kind {
        case .names:
            reads(module) + " · " + String(localized: "For \(files(module))")
        case .smartFiling:
            String(
                localized: "Reads the documents in folders you choose · Finds where files belong")
        }
    }

    /// What the add-on reads of a file, in words (ADR 0061, ADR 0062).
    static func reads(_ module: AddOnDescription) -> String {
        if module.names.neededContent.contains(.pageImages) {
            return String(localized: "Reads names and the pages of a file")
        }
        if !module.names.neededContent.isEmpty {
            return String(localized: "Reads names and the text of a file")
        }
        return String(localized: "Reads names only")
    }

    /// Which files the add-on is for, in words from its content types.
    static func files(_ module: AddOnDescription) -> String {
        let types = module.names.contentTypes.compactMap { UTType($0) }
        if types.contains(where: { $0 == .item || $0 == .data }) {
            return String(localized: "all files")
        }
        return types.compactMap(\.localizedDescription).sorted().joined(separator: ", ")
    }
}
