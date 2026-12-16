/// What Treewise shows for the items another app asks it to open, as with Show in Finder,
/// a folder dropped on the Dock icon or `open -a` (ADR 0177). macOS sends the same request
/// for all of them, so a file is shown in its folder and a folder is opened itself.
public enum OutsideRequest {
    /// One item asked for, as it is now.
    public struct Asked: Sendable {
        /// The item, or nil when it is gone.
        public var item: FileItem?
        /// The folder it is or was in, or nil when that cannot be shown.
        public var parent: FileItem?

        public init(item: FileItem?, parent: FileItem?) {
            self.item = item
            self.parent = parent
        }
    }

    /// A folder to show, with the items to select in it.
    public struct Showing: Equatable, Sendable {
        public var folder: FileItem.ID
        public var selection: [FileItem.ID]

        public init(folder: FileItem.ID, selection: [FileItem.ID]) {
            self.folder = folder
            self.selection = selection
        }
    }

    /// The folders to show for `asked`, each once, in the order they were first asked for.
    ///
    /// A folder is opened itself; a file, an archive among them, is selected in its folder; a
    /// file that is gone shows its folder with nothing selected.
    /// Postcondition: no two showings have the same folder.
    public static func showings(for asked: [Asked]) -> [Showing] {
        var showings: [Showing] = []
        for one in asked {
            let folder: FileItem.ID
            var selected: FileItem.ID?
            if let item = one.item, item.isContainer {
                folder = item.id
            } else if let parent = one.parent, parent.isContainer {
                folder = parent.id
                selected = one.item?.id
            } else {
                continue
            }
            let index =
                showings.firstIndex { $0.folder == folder }
                ?? {
                    showings.append(Showing(folder: folder, selection: []))
                    return showings.count - 1
                }()
            if let selected { showings[index].selection.append(selected) }
        }
        return showings
    }
}
