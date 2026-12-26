import AppKit
import TreewiseCore
import TreewiseUI

/// The side of a row in the overview: a warning or a repair's mark, the position among the
/// options with arrows to step through them and, for the selected row, Skip. As a value,
/// what decides the views it makes, so a side measured once is as large as every side
/// like it.
struct NameReviewRowSide: Hashable {
    /// What the selected row offers beside its name.
    enum Skip: Hashable {
        case none
        case backInList
        case undoSkip
        /// The menu with Skip, with the spelling the user can keep.
        case menu(keepWord: String?)
    }

    private static let spacing: CGFloat = 4

    /// Whether arrows step through the options.
    let steps: Bool
    /// The position among the options, as `1/3`.
    let position: String
    let repair: NameProposal.Repair?
    let hasProblem: Bool
    let skip: Skip

    /// The width of the place of a row's mark: that of the wider symbol, the warning.
    static let markWidth: CGFloat = 20

    /// The stack a side's views go in.
    @MainActor
    static func makeStack() -> NSStackView {
        let stack = NSStackView()
        stack.spacing = spacing
        return stack
    }
}

extension NameReviewRowSide {
    /// The side of the row of `entry` as the review has it now.
    @MainActor
    init(_ entry: NameProposalSession.Entry, isSelected: Bool, model: NameReviewModel) {
        steps = isSelected && (entry.position?.count ?? 0) > 1
        position = entry.position.map { "\($0.index + 1)/\($0.count)" } ?? ""
        repair = entry.currentRepair
        hasProblem =
            model.conflicts[entry.id] != nil || !entry.personalData.isEmpty
            || entry.currentPeriodNote != nil
            || (entry.currentName != nil && entry.problem != nil && entry.problem != .unchanged)
        if !isSelected {
            skip = .none
        } else if model.isAlwaysSkipped(entry.id) {
            skip = .backInList
        } else if entry.state == .skipped {
            skip = .undoSkip
        } else if entry.restsFitting || entry.isOutOfScope {
            skip = .none
        } else {
            skip = .menu(keepWord: model.keepableSpelling(of: entry.id))
        }
    }

    /// The side's views, which act on the row of `id`.
    @MainActor
    func views(id: FileItem.ID, model: NameReviewModel) -> [NSView] {
        // The mark first, so the position stands beside Skip.
        var views: [NSView] = [mark]
        if steps {
            views.append(Self.arrow("chevron.left") { model.step(id, by: .previous) })
        }
        let position = NSTextField(labelWithString: position)
        position.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        position.textColor = .secondaryLabelColor
        views.append(position)
        if steps { views.append(Self.arrow("chevron.right") { model.step(id, by: .next) }) }
        if let skip = skipControl(id: id, model: model) { views.append(skip) }
        return views
    }

    /// The row's mark, in one place of a fixed width, which stays empty without one: a
    /// warning where the row has a problem, else a bandage where the current option repairs
    /// the name. The rule of a repair is in the tooltip of either, so a row with both says
    /// so under its warning (ADR 0170).
    @MainActor
    private var mark: NSView {
        let text = repair.map(Self.repairText)
        let symbol = hasProblem ? "exclamationmark.triangle.fill" : "bandage"
        let mark = NSImageView(
            image: NSImage(systemSymbolName: symbol, accessibilityDescription: text) ?? NSImage())
        mark.contentTintColor = hasProblem ? Tint.problem : .secondaryLabelColor
        mark.alphaValue = hasProblem || repair != nil ? 1 : 0
        mark.toolTip = text
        mark.setAccessibilityElement(hasProblem || repair != nil)
        mark.setAccessibilityIdentifier(hasProblem ? "problemMark" : "repairMark")
        mark.widthAnchor.constraint(equalToConstant: Self.markWidth).isActive = true
        return mark
    }

    private static func repairText(_ repair: NameProposal.Repair) -> String {
        switch repair {
        case .spaces: String(localized: "Stray spaces removed")
        case .fixedText: String(localized: "Fixed text written as the pattern writes it")
        case .separator: String(localized: "Separator written as the pattern writes it")
        case .spelling: String(localized: "Sender spelled as the document spells it")
        case .kind: String(localized: "Kind of document written as the pattern writes it")
        }
    }

    @MainActor
    private static func arrow(_ symbol: String, run: @escaping @MainActor () -> Void)
        -> NSButton
    {
        let button = ActionButton(title: "", symbol: symbol, run: run)
        button.setAccessibilityLabel(
            symbol == "chevron.left" ? String(localized: "Previous") : String(localized: "Next"))
        return button
    }

    @MainActor
    private func skipControl(id: FileItem.ID, model: NameReviewModel) -> NSView? {
        switch skip {
        case .none:
            return nil
        case .backInList:
            return LinkButton(String(localized: "Back in List")) {
                Task { await model.stopAlwaysSkipping(id) }
            }
        case .undoSkip:
            return LinkButton(String(localized: "Undo Skip")) { model.undecide(id) }
        case .menu(let keepWord):
            return Self.skipMenu(id: id, model: model, keepWord: keepWord)
        }
    }

    @MainActor
    private static func skipMenu(id: FileItem.ID, model: NameReviewModel, keepWord: String?)
        -> NSView
    {
        let skip = NSPopUpButton(frame: .zero, pullsDown: true)
        skip.isBordered = false
        skip.controlSize = .small
        skip.font = TextStyle.small
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Skip"), action: nil, keyEquivalent: "")
        menu.addItem(ClosureMenuItem(String(localized: "Skip")) { model.skip(id) })
        menu.addItem(
            ClosureMenuItem(String(localized: "Always Skip")) {
                Task { await model.alwaysSkip(id) }
            })
        if let keepWord {
            menu.addItem(
                ClosureMenuItem(String(localized: "Keep “\(keepWord)” as the Spelling")) {
                    Task { await model.keepSpelling(of: id) }
                })
        }
        skip.menu = menu
        skip.setAccessibilityLabel(String(localized: "Skip"))
        return skip
    }
}
