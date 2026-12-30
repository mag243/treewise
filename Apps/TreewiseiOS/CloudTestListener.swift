import Foundation
import TreewiseCore

/// Hears of the changes in a folder for `CloudTest`, with what changed and where. It only
/// listens, as `FolderPresenter` does.
final class CloudTestListener: NSObject, NSFilePresenter, Sendable {
    enum Kind: String {
        case appeared, changed, moved
        case folderChanged = "the folder changed"
    }

    struct Event {
        let kind: Kind
        let path: String
        /// The folder whose listener heard it.
        let listener: String
        let time = ContinuousClock.now
    }

    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let path: String
    private let onEvent: @Sendable (Event) -> Void

    init(folder: FileItem.ID, onEvent: @escaping @Sendable (Event) -> Void) {
        presentedItemURL = URL(fileURLWithPath: folder.rawValue, isDirectory: true)
        path = Self.plain(folder.rawValue)
        presentedItemOperationQueue = Self.queue
        self.onEvent = onEvent
    }

    /// One for all listeners, as there may be one for each folder of a drive.
    private static let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    /// A path in one form: iOS gives the same folder with and without `/private`.
    static func plain(_ path: String) -> String {
        let prefix = "/private"
        return path.hasPrefix(prefix + "/") ? String(path.dropFirst(prefix.count)) : path
    }

    private func tell(_ kind: Kind, _ url: URL?) {
        onEvent(Event(kind: kind, path: url.map { Self.plain($0.path) } ?? path, listener: path))
    }

    func presentedSubitemDidAppear(at url: URL) { tell(.appeared, url) }
    func presentedSubitemDidChange(at url: URL) { tell(.changed, url) }
    func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) { tell(.moved, newURL) }
    func presentedItemDidChange() { tell(.folderChanged, nil) }
}
