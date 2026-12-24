import AppKit
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The patterns the names are made with, at the top of the overview (ADR 0203): one for each
/// add-on that is on, in practice one. Add-ons are turned on and off in Settings › Add-ons.
@MainActor
final class NameReviewAddOnsView: NSObject {
    private static let listMaximumHeight: CGFloat = 132
    private static let padding: CGFloat = 12
    private static let verticalPadding: CGFloat = 8
    private static let blockSpacing: CGFloat = 8
    /// The room around the patterns inside their scroll view, which would cut off the ring
    /// around the field being typed in.
    private static let ringRoom: CGFloat = 5

    private let model: NameReviewModel
    /// The app's licences, for Enter Licence Key… (ADR 0071).
    private let licences: LicenceKeeper?
    private let stack = NSStackView()
    private let blocks = NSStackView()
    private lazy var list = scrolling(blocks)
    private var shownBlocks: [String: AddOnBlock] = [:]
    /// The add-on whose pattern is being edited.
    private var editing: String?

    init(model: NameReviewModel, licences: LicenceKeeper?) {
        self.model = model
        self.licences = licences
        super.init()
    }

    func makeView() -> NSView {
        blocks.orientation = .vertical
        blocks.alignment = .leading
        blocks.spacing = Self.blockSpacing
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(
            top: Self.verticalPadding - Self.ringRoom, left: Self.padding - Self.ringRoom,
            bottom: Self.verticalPadding - Self.ringRoom, right: Self.padding - Self.ringRoom)
        stack.setViews([list], in: .leading)
        list.widthAnchor.constraint(
            equalTo: stack.widthAnchor, constant: -2 * (Self.padding - Self.ringRoom)
        ).isActive = true
        Observing.follow(self) { $0.update() }
        return stack
    }

    private func scrolling(_ content: NSView) -> NSScrollView {
        let document = FlippedView()
        content.translatesAutoresizingMaskIntoConstraints = false
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(content)
        let scroll = NSScrollView()
        scroll.documentView = document
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let height = scroll.heightAnchor.constraint(equalTo: document.heightAnchor)
        height.priority = .defaultHigh
        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            content.leadingAnchor.constraint(
                equalTo: document.leadingAnchor, constant: Self.ringRoom),
            content.trailingAnchor.constraint(
                equalTo: document.trailingAnchor, constant: -Self.ringRoom),
            content.topAnchor.constraint(equalTo: document.topAnchor, constant: Self.ringRoom),
            content.bottomAnchor.constraint(
                equalTo: document.bottomAnchor, constant: -Self.ringRoom),
            scroll.heightAnchor.constraint(lessThanOrEqualToConstant: Self.listMaximumHeight),
            height,
        ])
        return scroll
    }

    private func update() {
        var shown: [NSView] = []
        for module in model.modules where module.isOn {
            let block = shownBlocks[module.id] ?? makeBlock(for: module.id)
            shownBlocks[module.id] = block
            block.show(module, isEditing: editing == module.id, isFirst: shown.isEmpty)
            shown.append(block)
        }
        let patterns = shown
        // Only where a pattern holds a field no add-on that is on fills (ADR 0159).
        if model.mayLeaveOutUnfilledFields || model.leavesOutUnfilledFields {
            leaveOut.state = model.leavesOutUnfilledFields ? .on : .off
            shown.append(leaveOut)
        }
        guard blocks.arrangedSubviews != shown else { return }
        blocks.setViews(shown, in: .leading)
        for block in patterns {
            block.widthAnchor.constraint(equalTo: blocks.widthAnchor).isActive = true
        }
    }

    /// The folder's choice to leave out the fields no add-on that is on fills.
    private lazy var leaveOut: ClosureCheckbox = {
        let model = model
        return ClosureCheckbox(title: NameReviewText.leaveOutUnfilledFields) { isOn in
            Task { await model.leaveOutUnfilledFields(isOn) }
        }
    }()

    private func makeBlock(for id: String) -> AddOnBlock {
        AddOnBlock(
            moduleID: id, model: model,
            actions: AddOnBlockActions(
                edit: { [weak self] in self?.edit($0) },
                save: { [weak self] in self?.askNameToSave($0) },
                enterKey: { [weak self] in self?.enterKey() },
                startTrial: { [weak self] in self?.startTrial(of: $0) }))
    }

    private func edit(_ id: String?) {
        editing = id
        update()
    }

    // MARK: - Saving a pattern and entering a key

    /// Asks the name to save the add-on's pattern under (ADR 0068).
    private func askNameToSave(_ id: String) {
        guard let window = stack.window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Save Pattern")
        alert.informativeText = String(
            localized: "The pattern is kept under this name, to pick in other folders.")
        let name = NSTextField(string: "")
        name.placeholderString = String(localized: "Name")
        name.setFrameSize(
            NSSize(width: SavePatternAlert.fieldWidth, height: name.fittingSize.height))
        alert.accessoryView = name
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = name
        let model = model
        alert.beginSheetModal(for: window) { response in
            let text = name.stringValue.trimmingCharacters(in: .whitespaces)
            guard response == .alertFirstButtonReturn, !text.isEmpty else { return }
            _ = model.savePattern(of: id, as: name.stringValue)
        }
    }

    private func startTrial(of moduleID: String) {
        licences?.startTrial(of: moduleID)
        restart()
    }

    private func enterKey() {
        guard let window = stack.window else { return }
        let restart: () -> Void = { [weak self] in self?.restart() }
        LicenceKeyEntry.present(
            on: window, keeper: licences, host: AppServices.moduleHost, onUnlocked: restart)
    }

    /// Reads again with an add-on that may now work, after the notice that it reads
    /// documents' text, when it is due (ADR 0161).
    private func restart() {
        let model = model
        let licences = licences
        let window = stack.window
        Task {
            if let window {
                await ContentsNoticeAlert.askIfDue(
                    on: window, settings: AppServices.settings,
                    licence: licences?.context() ?? .none)
            }
            await model.start()
        }
    }
}

/// The size of the field in which a pattern's name is asked.
private enum SavePatternAlert {
    static let fieldWidth: CGFloat = 240
}
