import TreewiseCore

/// The folder settings as a review of a folder still to be made reads them (ADR 0189): that
/// folder has the settings it will be given, every other folder its own, and nothing is
/// saved, as the folder is not there.
struct FolderSettingsToBeGiven: FolderSettingsStoring {
    /// The settings of every other folder.
    let store: any FolderSettingsStoring
    /// The folder still to be made.
    let folder: FileItem.ID
    /// The settings it will be given, nil for none.
    let given: FolderSettings?

    func settings(forFolderAt path: String) async -> FolderSettings? {
        path == folder.rawValue ? given : await store.settings(forFolderAt: path)
    }

    func save(_ settings: FolderSettings, forFolderAt path: String) async {}

    func allSettings() async -> [String: FolderSettings] { await store.allSettings() }
}
