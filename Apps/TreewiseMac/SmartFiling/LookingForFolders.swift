import AppKit

/// "Looking for folders…" with a turning wheel in the middle of a list that is still empty.
@MainActor
final class LookingForFolders {
    private static let spacing: CGFloat = 8

    private let spinner = NSProgressIndicator()
    private lazy var text = NSStackView(views: [
        spinner, NSTextField(labelWithString: String(localized: "Looking for folders…")),
    ])

    /// Whether it shows.
    var shows = false {
        didSet {
            text.isHidden = !shows
            if shows { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        }
    }

    /// `list` with this over its middle.
    func over(_ list: NSView) -> NSView {
        spinner.style = .spinning
        spinner.controlSize = .small
        text.spacing = Self.spacing
        text.isHidden = !shows
        let holder = NSView()
        for view in [list, text] {
            view.translatesAutoresizingMaskIntoConstraints = false
            holder.addSubview(view)
        }
        NSLayoutConstraint.activate([
            list.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            list.topAnchor.constraint(equalTo: holder.topAnchor),
            list.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
            text.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            text.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
        ])
        return holder
    }
}

extension NSButton {
    /// Shows or hides the button and keeps its room, for one that has nothing true to say yet.
    func showsInItsRoom(_ shows: Bool) {
        alphaValue = shows ? 1 : 0
        // A button's cell is what VoiceOver finds, not the button.
        cell?.setAccessibilityElement(shows)
        isEnabled = shows
    }
}
