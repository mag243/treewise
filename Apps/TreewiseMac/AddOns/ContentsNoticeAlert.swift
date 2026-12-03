import AppKit
import TreewiseModuleInterface
import TreewiseUI

/// Says once on this Mac, as a sheet, that an add-on reads the text of documents, with an
/// example, and offers to turn it off (ADR 0161).
@MainActor
enum ContentsNoticeAlert {
    /// Asks on `window` when the notice is due, and returns once the user answered, or at
    /// once when it is not.
    static func askIfDue(on window: NSWindow, settings: BrowserSettings, licence: LicenceContext)
        async
    {
        guard
            let notice = await ContentsNotice.due(
                host: AppServices.moduleHost, licence: licence, settings: settings)
        else { return }
        let alert = alert(naming: NameReviewText.name(of: notice.addOn))
        let response = await alert.beginSheetModal(for: window)
        if response == .alertFirstButtonReturn {
            notice.keepOn(settings: settings)
        } else {
            notice.turnOff(settings: settings)
        }
    }

    private static func alert(naming name: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = String(localized: "\(name) reads the text in your documents")
        let reads = String(
            localized:
                "To fill in a name, it reads the first pages of a PDF: the date, the sender, the kind of document and its number. An invoice saved as “scan0042.pdf” becomes “2026.03.14 Acme - Invoice 2026-0113.pdf”."
        )
        let stays = String(
            localized:
                "The text stays on this Mac, and only the values it found are kept. With it off, names are suggested from the names of the other files in the folder only."
        )
        alert.informativeText = reads + "\n\n" + stays
        alert.addButton(withTitle: String(localized: "Keep On"))
        alert.addButton(withTitle: String(localized: "Turn Off"))
        alert.window.identifier = NSUserInterfaceItemIdentifier("contentsNotice")
        return alert
    }
}
