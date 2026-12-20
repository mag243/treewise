import AppKit
import TreewiseUI

/// File › File, which finds out where the selected files belong (ADR 0185). It is in the
/// menu only while Smart Filing works, so the free app shows nothing of it (ADR 0188); it
/// comes and goes as that changes and not as the menu is read, as `FileMenuTemplates` says.
@MainActor
final class FileMenuSmartFiling: NSObject {
    /// Kept for the app's life, as the menu is built once.
    static let shared = FileMenuSmartFiling()

    /// The menu item.
    let item = NSMenuItem(
        title: SmartFilingText.file, action: #selector(BrowserWindowController.fileSelection(_:)),
        keyEquivalent: "")

    override private init() {
        super.init()
        item.isHidden = true
        Observing.follow(self) { $0.item.isHidden = !SmartFilingService.shared.keeper.isWorking }
    }
}
