/// One month, quarter or half of a year that a folder is of (ADR 0190).
public struct SmartFilingPeriod: Hashable, Sendable {
    /// Whether it is a month, a quarter or a half.
    public let repeating: FolderRepeat
    /// Which one, counted from 1.
    public let occurrence: Int

    /// The `occurrence`th month, quarter or half.
    public init(repeating: FolderRepeat, occurrence: Int) {
        self.repeating = repeating
        self.occurrence = occurrence
    }

    /// The month, quarter or half that `month`, 1 to 12, is in.
    ///
    /// Precondition: `month` is from 1 to 12.
    public init(repeating: FolderRepeat, month: Int) {
        precondition((1...Self.months).contains(month), "`month` is from 1 to 12")
        self.init(
            repeating: repeating,
            occurrence: (month - 1) / (Self.months / repeating.count) + 1)
    }

    /// The months of a year.
    private static let months = 12
}
