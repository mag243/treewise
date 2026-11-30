import TreewiseCore

/// Whether the user's commands may run without asking (ADR 0155): one whose text came
/// through sync asks first.
extension BrowserSettings {
    /// Whether `command` may run without asking, or why not.
    public func standing(of command: CustomCommand) -> ApprovedCommands.Standing {
        approvedCommands.standing(of: command)
    }

    /// Marks the text of `command` seen on this Mac, as when the user chose to run it; the
    /// other devices are not told.
    public func approve(_ command: CustomCommand) {
        approvedCommands.approve(command)
    }

    /// Gives `command` back the text this Mac saw, as a change made here, so the sync takes
    /// it to the other devices; nothing when its text did not change outside this Mac.
    public func restorePrevious(_ command: CustomCommand) {
        guard case .changed(let previous) = standing(of: command) else { return }
        customCommands.change(command.id, command: previous)
    }
}
