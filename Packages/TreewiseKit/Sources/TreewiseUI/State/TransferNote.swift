import TreewiseCore

/// What was moved or copied to a folder no half of the window shows, said until the next
/// change or the next folder, with a way there and back (ADR 0204).
public struct TransferNote: Equatable, Sendable {
    public let mode: TransferMode
    /// The name of the one item, or nil for several.
    public let item: String?
    public let count: Int
    public let folder: FileItem.ID
    public let folderName: String
}
