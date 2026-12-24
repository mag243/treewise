import Observation
import TreewiseCore

/// What Go to Folder lists while pieces of a name are typed (ADR 0205): the recent folders
/// that fit at once, then the others as they are found.
@MainActor
@Observable
public final class GoToFolderModel {
    /// Why a folder is in the list.
    public enum Group: Sendable {
        case recent
        case other
        /// The folder a typed path names.
        case path
    }

    /// A folder in the list.
    public struct Row: Identifiable, Equatable, Sendable {
        public let id: FileItem.ID
        public let name: String
        /// The names of the folders it is in, the outermost first.
        public let above: [String]
        public let group: Group
    }

    /// The most folders shown.
    public static let mostRows = 8
    /// How many of them are left to other folders when many recent ones fit.
    public static let leastOthers = 3
    /// How long typing rests before the index is asked.
    public static let defaultDelay = Duration.milliseconds(120)

    /// The folders that fit, the recent ones first.
    public private(set) var rows: [Row] = []
    /// The row Return opens; nil until something is typed or an arrow is pressed.
    public private(set) var marked: Int?
    /// Whether what is typed fits no folder, known once the search ended.
    public private(set) var foundNothing = false
    /// The pieces typed, for marking them in the names.
    public private(set) var query = FolderQuery("")
    /// What is typed.
    public var text = "" {
        didSet { if text != oldValue { search() } }
    }

    @ObservationIgnored private var recent: [FileItem.ID]
    @ObservationIgnored private let shown: FileItem.ID?
    @ObservationIgnored private let finder: any FolderFinding
    @ObservationIgnored private let delay: Duration
    @ObservationIgnored private let names: (FileItem.ID) -> [String]
    @ObservationIgnored private let resolve: (String) -> FileItem.ID?
    @ObservationIgnored private let isFolder: (FileItem.ID) async -> Bool
    @ObservationIgnored private var others: [FileItem.ID] = []
    @ObservationIgnored private var searching: Task<Void, Never>?

    /// - Parameters:
    ///   - recent: the folders shown lately, the newest first.
    ///   - shown: the folder the window shows, which is not offered before typing.
    ///   - finder: finds the other folders.
    ///   - delay: how long typing rests before `finder` is asked.
    ///   - names: a folder's name, last, after those of the folders it is in.
    ///   - resolve: the folder a typed path names.
    ///   - isFolder: whether there is a folder.
    public init(
        recent: [FileItem.ID], shown: FileItem.ID?, finder: any FolderFinding,
        delay: Duration = GoToFolderModel.defaultDelay,
        names: @escaping (FileItem.ID) -> [String],
        resolve: @escaping (String) -> FileItem.ID?,
        isFolder: @escaping (FileItem.ID) async -> Bool
    ) {
        self.recent = recent
        self.shown = shown
        self.finder = finder
        self.delay = delay
        self.names = names
        self.resolve = resolve
        self.isFolder = isFolder
        rows = recentRows()
    }

    /// The row Return opens.
    public var markedRow: Row? {
        marked.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
    }

    /// Marks the next row, or the previous one, going round at the ends.
    public func moveMark(by step: Int) {
        guard !rows.isEmpty else { return }
        guard let marked else {
            self.marked = step > 0 ? 0 : rows.count - 1
            return
        }
        self.marked = (marked + step + rows.count) % rows.count
    }

    /// Marks the row of `id`, as a click does where a second one opens it.
    public func mark(_ id: FileItem.ID) {
        marked = rows.firstIndex { $0.id == id }
    }

    /// Leaves out the recent folders that are gone, as they are found out.
    public func leaveOutGone() async {
        for id in recent where await !isFolder(id) {
            guard !Task.isCancelled else { return }
            recent.removeAll { $0 == id }
            if rows.contains(where: { $0.id == id }) { show() }
        }
    }

    /// Ends the search under way, as when the field closes.
    public func stop() { searching?.cancel() }

    /// Waits for the search under way.
    public func settled() async { await searching?.value }

    private func search() {
        searching?.cancel()
        query = FolderQuery(text)
        foundNothing = false
        marked = nil
        guard !query.isEmpty else {
            others = []
            return show()
        }
        if query.isPath { others = [] }
        show()
        let (query, text) = (query, text)
        searching = Task { [weak self, finder, delay] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            if query.isPath {
                await self?.showPath(text)
            } else {
                let found = await finder.folders(matching: query)
                guard !Task.isCancelled else { return }
                self?.show(found)
            }
        }
    }

    private func show(_ found: [FileItem.ID]) {
        others = found
        show()
        foundNothing = rows.isEmpty
    }

    private func showPath(_ text: String) async {
        let folder = resolve(text)
        var isThere = false
        if let folder { isThere = await isFolder(folder) }
        guard !Task.isCancelled else { return }
        rows = isThere ? folder.map { [row($0, .path)] } ?? [] : []
        marked = rows.isEmpty ? nil : 0
        foundNothing = rows.isEmpty
    }

    /// Shows what fits now; the mark stays on its folder, else goes to the first.
    private func show() {
        let kept = markedRow?.id
        if query.isEmpty {
            rows = recentRows()
        } else if query.isPath {
            rows = []
        } else {
            let known = Set(recent)
            let lately = fitting(recent).map { row($0, .recent) }
            let further = fitting(others.filter { !known.contains($0) }).map { row($0, .other) }
            let room = Self.mostRows - min(further.count, Self.leastOthers)
            rows = Array((lately.prefix(room) + further).prefix(Self.mostRows))
        }
        marked = rows.firstIndex { $0.id == kept }
        if marked == nil, !query.isEmpty, !rows.isEmpty { marked = 0 }
    }

    private func recentRows() -> [Row] {
        recent.filter { $0 != shown }.prefix(Self.mostRows).map { row($0, .recent) }
    }

    /// The folders that fit, the best first; those that fit as well stay in their order.
    private func fitting(_ folders: [FileItem.ID]) -> [FileItem.ID] {
        folders.compactMap { id in query.fit(of: names(id)).map { (id: id, fit: $0) } }
            .enumerated()
            .sorted {
                $0.element.fit == $1.element.fit
                    ? $0.offset < $1.offset : $0.element.fit > $1.element.fit
            }
            .map(\.element.id)
    }

    private func row(_ id: FileItem.ID, _ group: Group) -> Row {
        let names = names(id)
        return Row(
            id: id, name: names.last ?? id.rawValue, above: Array(names.dropLast()), group: group)
    }
}
