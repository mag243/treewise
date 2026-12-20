import AppKit

/// More About This: what filing reads, what it keeps and where, who reads it, and how the
/// user takes the leave back (ADR 0187). It opens beside the sheet that asks for the leave,
/// so the user can read it before they give it.
@MainActor
final class SmartFilingAboutWindow {
    static let shared = SmartFilingAboutWindow()

    private static let size = NSSize(width: 480, height: 460)
    private static let inset = NSSize(width: 20, height: 16)
    private static let headingSpacing: CGFloat = 2
    private static let paragraphSpacing: CGFloat = 12

    private var window: NSWindow?

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        // A panel, which can be used while a sheet is open on another window.
        let window = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        window.title = String(localized: "What Smart Filing Reads and Keeps")
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.isRestorable = false
        let scroll = NSTextView.scrollableTextView()
        if let text = scroll.documentView as? NSTextView {
            text.isEditable = false
            text.textContainerInset = Self.inset
            text.textStorage?.setAttributedString(Self.text())
            text.setAccessibilityIdentifier("smartFilingAbout")
        }
        window.contentView = scroll
        window.center()
        return window
    }

    private static func text() -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (heading, body) in sections {
            let above = NSMutableParagraphStyle()
            above.paragraphSpacing = headingSpacing
            let below = NSMutableParagraphStyle()
            below.paragraphSpacing = paragraphSpacing
            result.append(
                NSAttributedString(
                    string: heading + "\n",
                    attributes: [
                        .font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize),
                        .foregroundColor: NSColor.labelColor, .paragraphStyle: above,
                    ]))
            result.append(
                NSAttributedString(
                    string: body + "\n",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                        .foregroundColor: NSColor.labelColor, .paragraphStyle: below,
                    ]))
        }
        return result
    }

    private static var sections: [(String, String)] {
        [
            (
                String(localized: "What Treewise reads"),
                String(
                    localized:
                        "PDF, .txt and .md files: of a folder to learn from, those of the years you chose in the folders you ticked; of a folder to watch, each new one. Of a PDF it reads the first three pages. It reads nothing else on the Mac unless you ask where a file belongs."
                )
            ),
            (
                String(localized: "What it keeps"),
                String(
                    localized:
                        "Of each document: who sent it, what kind it is, what it is about, the years in it, and the words it uses, as a list without their order, without numbers, and each long word by its start. Such a list says something of a document, as names in it do. The text is not kept."
                )
            ),
            (
                String(localized: "Where"),
                String(
                    localized:
                        "On this Mac, in Treewise's own folder. It is not sent anywhere and not synced. If you sync settings through a cloud drive, which folders you pointed at goes along to your other devices; what was read does not."
                )
            ),
            (
                String(localized: "Who reads it"),
                String(
                    localized:
                        "Treewise and its add-on. The add-on runs apart: it gets data and gives data back, and reaches no file and no network."
                )
            ),
            (
                String(localized: "Taking it back"),
                String(
                    localized:
                        "Remove a folder from the list in Settings, and what was kept of it is removed at once. Untick a folder there, and the same goes for that folder. The report shows what was read. While Treewise is quit, nothing is read."
                )
            ),
        ]
    }
}
