import Foundation
import TreewiseCore
import TreewiseFileSystem
import UIKit

/// The lists of the added locations that are slow to read, as those in a cloud drive
/// (ADR 0218). A list stays while its location does, whatever else is added or removed.
struct CloudCatalogs {
    private var catalogs: [FileItem.ID: FolderCatalog] = [:]
    /// Where the lists are kept between two runs of the app.
    private let folder: URL

    init(in folder: URL) { self.folder = folder }

    /// The lists, for a window's browser.
    var shared: FolderCatalogs {
        FolderCatalogs(Array(catalogs.values), isInside: Self.isInside)
    }

    /// Makes a list for each slow folder that has none and forgets those of folders that are
    /// not added any more. A folder inside another slow one is in that one's list.
    /// `isComplete` says whether these are all the folders that were added; while one is out
    /// of reach, the lists on disk stay.
    mutating func follow(_ folders: [URL], isComplete: Bool, reader: LocalFileSystem) {
        let slow = folders.map { FileItem.ID($0.standardizedFileURL.path) }
            .filter { TestRun.hasCloudDrives || !reader.readsQuickly($0) }
        let outermost = slow.filter { folder in
            !slow.contains { $0 != folder && Self.isInside(folder, $0) }
        }
        catalogs = Dictionary(
            outermost.map { ($0, catalogs[$0] ?? catalog(of: $0, reader: reader)) },
            uniquingKeysWith: { first, _ in first })
        if isComplete { CatalogFile.emptyAll(in: folder, except: outermost) }
    }

    private func catalog(of root: FileItem.ID, reader: LocalFileSystem) -> FolderCatalog {
        FolderCatalog(root: root, keeper: CatalogFile(root: root, in: folder)) {
            try await reader.contentsOnOwnThread(of: $0)
        }
    }

    /// Keeps every list as the app leaves the front, in the time the system gives for that.
    @MainActor
    func keepBeforeStopping() {
        let application = UIApplication.shared
        var time = UIBackgroundTaskIdentifier.invalid
        let end: @MainActor @Sendable () -> Void = {
            guard time != .invalid else { return }
            application.endBackgroundTask(time)
            time = .invalid
        }
        time = application.beginBackgroundTask(withName: "Cloud folders", expirationHandler: end)
        Task {
            for catalog in catalogs.values { await catalog.keep() }
            end()
        }
    }

    private static let isInside: @Sendable (FileItem.ID, FileItem.ID) -> Bool = { folder, root in
        folder == root || folder.rawValue.hasPrefix(root.rawValue + "/")
    }
}
