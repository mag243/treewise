import AppKit

/// A list of the window that chooses a folder with what stands over it, which the field's
/// list can lie over (ADR 0204).
@MainActor
class ChooserColumn: NSStackView {
    /// Whether the field's list lies over it: what is not seen is not read out either.
    var isCovered = false

    override func accessibilityChildren() -> [Any]? {
        isCovered ? [] : super.accessibilityChildren()
    }
}
