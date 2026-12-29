import TreewiseCore

/// A UI test's file system in which one folder takes long to read, as one in the cloud does
/// (`TestRun.slowFolder`). It only reads: a window on it changes no files.
struct SlowFolder: FileSystemProviding {
    private static let readingTime = Duration.seconds(4)

    let fileSystem: any FileSystemProviding
    /// The name of the folder.
    let name: String

    func contents(of folder: FileItem.ID) async throws -> [FileItem] {
        if folder.rawValue.hasSuffix("/" + name) { try await Task.sleep(for: Self.readingTime) }
        return try await fileSystem.contents(of: folder)
    }

    func item(at id: FileItem.ID) async throws -> FileItem { try await fileSystem.item(at: id) }

    func locations() async throws -> [FileItem] { try await fileSystem.locations() }

    func favorites() async throws -> [FileItem] { try await fileSystem.favorites() }

    func availableCapacity(of folder: FileItem.ID) async throws -> Int64? {
        try await fileSystem.availableCapacity(of: folder)
    }

    func readsQuickly(_ folder: FileItem.ID) -> Bool { fileSystem.readsQuickly(folder) }
}
