import AppKit
import TreewiseCore
import TreewiseUI

/// The side of a row in the overview: the other options, the position among them, a
/// warning and, for the selected row, Skip.
extension NameReviewRowView {
    func sideViews(_ entry: NameProposalSession.Entry, _ isSelected: Bool) -> [NSView] {
        let model = model
        let id = id
        let steps = isSelected && (entry.position?.count ?? 0) > 1
        var views: [NSView] = []
        if steps {
            views.append(Self.arrow("chevron.left") { model.step(id, by: .previous) })
        }
        let position = NSTextField(
            labelWithString: entry.position.map { "\($0.index + 1)/\($0.count)" } ?? "")
        position.font = .monospacedDigitSystemFont(
            ofSize: NSFont.smallSystemFontSize, weight: .regular)
        position.textColor = .secondaryLabelColor
        views.append(position)
        if steps { views.append(Self.arrow("chevron.right") { model.step(id, by: .next) }) }
        views.append(repairMark(entry.currentRepair))
        let warning = NSImageView(
            image: NSImage(
                systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
                ?? NSImage())
        warning.contentTintColor = Tint.problem
        warning.alphaValue = hasProblem(entry) ? 1 : 0
        views.append(warning)
        if isSelected, let skip = skipControl(entry) { views.append(skip) }
        return views
    }

    /// A bandage where the current option repairs the name, with the rule in its tooltip;
    /// it holds its place without one, so the columns stay put (ADR 0170).
    private func repairMark(_ repair: NameProposal.Repair?) -> NSView {
        let text = repair.map(Self.repairText) ?? ""
        let mark = NSImageView(
            image: NSImage(systemSymbolName: "bandage", accessibilityDescription: text) ?? NSImage()
        )
        mark.contentTintColor = .secondaryLabelColor
        mark.alphaValue = repair == nil ? 0 : 1
        mark.toolTip = repair == nil ? nil : text
        mark.setAccessibilityElement(repair != nil)
        mark.setAccessibilityIdentifier("repairMark")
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

    private func hasProblem(_ entry: NameProposalSession.Entry) -> Bool {
        model.conflicts[entry.id] != nil || !entry.personalData.isEmpty
            || (entry.currentName != nil && entry.problem != nil && entry.problem != .unchanged)
    }

    private static func arrow(_ symbol: String, run: @escaping @MainActor () -> Void)
        -> NSButton
    {
        let button = ActionButton(title: "", symbol: symbol, run: run)
        button.setAccessibilityLabel(
            symbol == "chevron.left" ? String(localized: "Previous") : String(localized: "Next"))
        return button
    }

    private func skipControl(_ entry: NameProposalSession.Entry) -> NSView? {
        let model = model
        let id = id
        if model.isAlwaysSkipped(id) {
            return LinkButton(String(localized: "Back in List")) {
                Task { await model.stopAlwaysSkipping(id) }
            }
        }
        if entry.state == .skipped {
            return LinkButton(String(localized: "Undo Skip")) { model.undecide(id) }
        }
        guard !entry.restsFitting, !entry.isOutOfScope else { return nil }
        let skip = NSPopUpButton(frame: .zero, pullsDown: true)
        skip.isBordered = false
        skip.controlSize = .small
        skip.font = .preferredFont(forTextStyle: .caption1)
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Skip"), action: nil, keyEquivalent: "")
        menu.addItem(ClosureMenuItem(String(localized: "Skip")) { model.skip(id) })
        menu.addItem(
            ClosureMenuItem(String(localized: "Always Skip")) {
                Task { await model.alwaysSkip(id) }
            })
        if let word = model.keepableSpelling(of: id) {
            menu.addItem(
                ClosureMenuItem(String(localized: "Keep “\(word)” as the Spelling")) {
                    Task { await model.keepSpelling(of: id) }
                })
        }
        skip.menu = menu
        skip.setAccessibilityLabel(String(localized: "Skip"))
        return skip
    }
}
