/// What Treewise does at launch about the Mac's file viewer setting, which names the app
/// that shows files in Finder's place (ADR 0177). The setting can change outside Treewise,
/// as by a macOS update, in Terminal or by another app; Treewise does not guess which.
public enum FileViewerCheck: Equatable, Sendable {
    /// The setting is as the user chose.
    case nothing
    /// The setting names Treewise though the user did not choose that here: it counts as
    /// chosen from now on.
    case adopt
    /// The setting is gone and the user chose to have it written again unasked.
    case writeAgain
    /// The user chose Treewise and the setting names another app or none: ask whether to
    /// turn it on again. `other` is that app, or nil when it names none.
    case ask(other: String?)

    /// Finder's bundle identifier; a setting that names Finder is as good as gone.
    public static let finder = "com.apple.finder"

    /// What to do at launch.
    ///
    /// - Parameters:
    ///   - wanted: whether the user chose Treewise as the file viewer.
    ///   - named: the bundle identifier the setting names, or nil when it is not set.
    ///   - own: Treewise's bundle identifier.
    ///   - restoresUnasked: whether the user chose to have a setting that is gone written
    ///     again without being asked.
    /// Postcondition: another app named is never answered with `.writeAgain`.
    public static func atLaunch(
        wanted: Bool, named: String?, own: String, restoresUnasked: Bool
    ) -> FileViewerCheck {
        if named == own { return wanted ? .nothing : .adopt }
        guard wanted else { return .nothing }
        guard let named, named != finder else {
            return restoresUnasked ? .writeAgain : .ask(other: nil)
        }
        return .ask(other: named)
    }
}
