import TreewiseCore

/// What another device changed, taken over without telling it back to the sync (ADR 0144).
extension BrowserSettings {
    /// Takes over saved patterns another device changed, without telling them back.
    public func takeOver(_ patterns: SavedPatterns) {
        isTakingOver = true
        defer { isTakingOver = false }
        savedPatterns = patterns
    }

    /// Takes over commands another device changed, without telling them back.
    public func takeOver(_ commands: CustomCommands) {
        isTakingOver = true
        defer { isTakingOver = false }
        customCommands = commands
    }

    /// Takes over a Recognition list another device changed, without telling it back.
    public func takeOver(_ list: RecognitionList) {
        isTakingOver = true
        defer { isTakingOver = false }
        recognition = list
    }
}
