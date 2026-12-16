/// Where a folder or file another app asks Treewise to show opens (ADR 0177).
public enum OutsidePlacement: String, Sendable, CaseIterable {
    /// In a new tab of the browser window used last.
    case newTab
    /// In a window of its own.
    case newWindow
}
