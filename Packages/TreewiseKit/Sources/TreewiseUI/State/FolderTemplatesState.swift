import Observation
import TreewiseCore

/// What every window shares of folder structure templates and changes while Treewise
/// runs (ADR 0099, ADR 0101): the structure Copy Folder Structure copied, and the names of
/// the add-ons the build carries. Observable, so a view that shows it follows a change.
@MainActor
@Observable
public final class FolderTemplatesState {
    /// The structure Copy Folder Structure copied, for Paste Folder Structure… in any window
    /// (ADR 0099); nil until a folder's structure is copied.
    public var copiedStructure: FolderTree?
    /// The name of each add-on the build carries, by its id, for the name settings a
    /// template keeps (ADR 0101).
    public private(set) var addOnNames: [String: String] = [:]

    public init() {}

    /// Keeps the names found of the add-ons.
    public func found(addOnNames: [String: String]) {
        self.addOnNames = addOnNames
    }
}
