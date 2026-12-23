import AppKit

/// The fonts of the design language that are not a control's own (ADR 0200): explaining text
/// is small and grey everywhere, and a pattern small and monospaced.
@MainActor
enum TextStyle {
    /// Explanations, notes and a row's second line.
    static let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    /// Patterns, keywords and commands.
    static let pattern = NSFont.monospacedSystemFont(
        ofSize: NSFont.smallSystemFontSize, weight: .regular)
}
