import AppKit
import TreewiseUI

/// A sheet with a list, which opens as small as its contents allow, can be made larger, and
/// opens the next time as the user left it (ADR 0204). Its view says what grows, as
/// `SheetLayout.growing` does.
@MainActor
final class GrowingSheetWindow: NSWindow, NSWindowDelegate {
    private var kept: KeptSheetSize?

    /// - Parameters:
    ///   - controller: the sheet's contents.
    ///   - key: the setting its size is kept under.
    ///   - parent: the window the sheet will hang on, which says how much room there is.
    convenience init(_ controller: NSViewController, keptAs key: String, on parent: NSWindow) {
        self.init(contentViewController: controller)
        styleMask.insert(.resizable)
        let kept = KeptSheetSize(key: key, store: LaunchOptions.settingsStore)
        self.kept = kept
        setContentSize(
            kept.opening(least: controller.view.fittingSize, most: Self.room(below: parent)))
        delegate = self
    }

    /// The room a sheet on `parent` has: as wide as the screen, from under the title bar to
    /// the screen's bottom.
    private static func room(below parent: NSWindow) -> CGSize {
        guard let visible = (parent.screen ?? .main)?.visibleFrame else { return .zero }
        let top = parent.frame.minY + parent.contentLayoutRect.maxY
        return CGSize(width: visible.width, height: top - visible.minY)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        kept?.keep(contentRect(forFrameRect: frame).size)
    }
}
