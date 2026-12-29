import Observation
import TreewiseCore

/// What Go to Folder and the address bar list while pieces of a name or a path are typed
/// (ADR 0205, 0208): the folders in the one shown and the recent folders that fit at once,
/// then the others as they are found; for a path, the folders it leads to.
@MainActor
@Observable
public final class GoToFolderModel {
    /// Why a folder is in the list.
    public enum Group: Equatable, Sendable {
        /// It is in the folder shown.
        case here
        case recent
        /// It is a favorite, where these have a group of their own, as on the iPad (ADR 0213).
        case favorite
        case other
        /// The folder a typed path names.
        case path
        /// It is in the folder of this name, to which a typed path leads.
        case inside(String)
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
    /// How many recent folders show before typing where the favorites show below them.
    public static let recentAboveFavorites = 5
    /// How many of them are left to other folders when many recent ones fit.
    public static let leastOthers = 3
    /// How long typing rests before the index is asked.
    public static let defaultDelay = Duration.milliseconds(120)

    /// The folders that fit, by their group.
    public private(set) var rows: [Row] = []
    /// The row that is marked; nil until something is typed or an arrow is pressed. Return
    /// opens `chosenRow`, as this one may be of what was typed before.
    public private(set) var marked: Int?
    /// Whether what is typed fits no folder, known once the search ended.
    public private(set) var foundNothing = false
    /// Whether the other folders are still being looked for.
    public private(set) var isLooking = false
    /// The pieces typed, for marking them in the names.
    public private(set) var query = FolderQuery("")
    /// The folder the window shows: a relative path starts there, and it is not offered
    /// before typing. After a change, `prepare` reads the folders in it.
    @ObservationIgnored public var shown: FileItem.ID? {
        didSet { if shown != oldValue { here = [] } }
    }
    /// What is typed.
    public var text = "" {
        didSet { if text != oldValue { search() } }
    }

    @ObservationIgnored private var recent: [FileItem.ID]
    @ObservationIgnored private let favorites: [FileItem.ID]
    @ObservationIgnored private var here: [FileItem.ID] = []
    /// What the text becomes when a folder a path leads to is filled in.
    @ObservationIgnored private var filledIn: [FileItem.ID: String] = [:]
    @ObservationIgnored private let finder: any FolderFinding
    @ObservationIgnored private let delay: Duration
    @ObservationIgnored private let names: (FileItem.ID) -> [String]
    @ObservationIgnored private let paths: TypedFolders
    @ObservationIgnored private var others: [FileItem.ID] = []
    @ObservationIgnored private var searching: Task<Void, Never>?
    /// Whether the rows are those of what was typed before: they stay until the next are
    /// known, so the list does not flicker while typing.
    @ObservationIgnored private var isBehind = false {
        didSet { if !isBehind { endWaiting() } }
    }
    /// Who waits for the list to show what was typed last.
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []

    /// - Parameters:
    ///   - recent: the folders shown lately, the newest first.
    ///   - favorites: the favorites, for a list that shows them as well.
    ///   - shown: the folder the window shows.
    ///   - finder: finds the other folders.
    ///   - delay: how long typing rests before `finder` is asked.
    ///   - home: the path `~` stands for.
    ///   - names: a folder's name, last, after those of the folders it is in.
    ///   - subfolders: the folders in a folder, in the order they are listed.
    ///   - isFolder: whether there is a folder.
    public init(
        recent: [FileItem.ID], favorites: [FileItem.ID] = [], shown: FileItem.ID?,
        finder: any FolderFinding,
        delay: Duration = GoToFolderModel.defaultDelay,
        home: String, names: @escaping (FileItem.ID) -> [String],
        subfolders: @escaping (FileItem.ID) async -> [FileItem],
        isFolder: @escaping (FileItem.ID) async -> Bool
    ) {
        self.recent = recent
        self.favorites = favorites
        self.shown = shown
        self.finder = finder
        self.delay = delay
        self.names = names
        paths = TypedFolders(home: home, subfolders: subfolders, isFolder: isFolder)
        rows = recentRows()
    }

    /// The row Return opens.
    public var markedRow: Row? {
        marked.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
    }

    /// The row Return opens, once the list shows the first that fits what was typed last, or
    /// that nothing does; the rest of the search is not waited for.
    public func chosenRow() async -> Row? {
        while isBehind, searching != nil {
            await withCheckedContinuation { waiting.append($0) }
        }
        return isBehind ? nil : markedRow
    }

    /// Writes the marked folder into the text, as ⇥ does while a path is typed. Returns
    /// whether that changed the text.
    public func fillInMarked() -> Bool {
        guard query.isPath, let row = markedRow, let filled = filledIn[row.id], filled != text
        else { return false }
        text = filled
        return true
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

    /// Reads the folders in the one shown, which come first when they fit.
    public func prepare() async {
        guard let folder = shown else { return }
        let folders = await paths.subfolders(folder).map(\.id)
        guard !Task.isCancelled, folder == shown else { return }
        here = folders
        guard !query.isEmpty, !query.isPath else { return }
        showFitting()
    }

    /// Leaves out the recent folders that are gone, as they are found out.
    public func leaveOutGone() async {
        for id in recent where await !paths.isFolder(id) {
            guard !Task.isCancelled else { return }
            recent.removeAll { $0 == id }
            if !isBehind, rows.contains(where: { $0.id == id }) { show() }
        }
    }

    /// Ends the search under way, as when the field closes.
    public func stop() {
        searching?.cancel()
        searching = nil
        endWaiting()
    }

    private func endWaiting() {
        let ended = waiting
        waiting = []
        for waiter in ended { waiter.resume() }
    }

    /// Waits for the search under way.
    public func settled() async { await searching?.value }

    private func search() {
        searching?.cancel()
        query = FolderQuery(text)
        guard !query.isEmpty else {
            (others, foundNothing, isBehind, marked) = ([], false, false, nil)
            isLooking = false
            return show()
        }
        isBehind = true
        isLooking = true
        if query.isPath { others = [] } else { showFitting() }
        let (query, text) = (query, text)
        searching = Task { [weak self, finder, delay] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            if query.isPath {
                await self?.showPath(text)
            } else {
                for await found in finder.results(matching: query) {
                    guard !Task.isCancelled else { return }
                    self?.show(found)
                }
                guard !Task.isCancelled else { return }
                self?.endSearch()
            }
        }
    }

    /// Shows the folders of a name known already, if any fits; else what shows stays until
    /// the search ends.
    private func showFitting() {
        guard !fittingRows().isEmpty else { return }
        if isBehind { marked = nil }
        (isBehind, foundNothing) = (false, false)
        show()
    }

    /// Shows the other folders found so far; what shows stays while none fits yet.
    private func show(_ found: [FileItem.ID]) {
        others = found
        showFitting()
    }

    /// Shows what fits now that every folder was looked at.
    private func endSearch() {
        isLooking = false
        if isBehind { marked = nil }
        isBehind = false
        show()
        foundNothing = rows.isEmpty
    }

    private func showPath(_ text: String) async {
        let found = await paths.found(for: text, current: shown?.shownPath ?? paths.home)
            .prefix(Self.mostRows)
        guard !Task.isCancelled else { return }
        isBehind = false
        isLooking = false
        filledIn = Dictionary(
            found.map { ($0.id, $0.filledIn) }, uniquingKeysWith: { first, _ in first })
        rows = found.map { folder in
            row(folder.id, folder.parent.map { .inside(names($0).last ?? "") } ?? .path)
        }
        marked = rows.isEmpty ? nil : 0
        foundNothing = rows.isEmpty
    }

    /// Shows what fits now; the mark stays on its folder, else goes to the first.
    private func show() {
        let kept = markedRow?.id
        if query.isEmpty {
            rows = recentRows()
        } else if !query.isPath {
            rows = fittingRows()
        }
        marked = rows.firstIndex { $0.id == kept }
        if marked == nil, !query.isEmpty, !rows.isEmpty { marked = 0 }
    }

    /// The folders that fit, each once, with room left for those further away.
    private func fittingRows() -> [Row] {
        let inShown = fitting(here, byOwnName: true).map { row($0, .here) }
        var known = Set(inShown.map(\.id))
        let lately = fitting(recent.filter { !known.contains($0) }).map { row($0, .recent) }
        known.formUnion(recent)
        let kept = fitting(favorites.filter { !known.contains($0) }).map { row($0, .favorite) }
        known.formUnion(favorites)
        let further = fitting(others.filter { !known.contains($0) }).map { row($0, .other) }
        let own = lately + kept
        let elsewhere = min(own.count + further.count, Self.leastOthers)
        let near = inShown.prefix(Self.mostRows - elsewhere)
        let room = max(0, Self.mostRows - near.count - min(further.count, Self.leastOthers))
        return Array((near + own.prefix(room) + further).prefix(Self.mostRows))
    }

    private func recentRows() -> [Row] {
        let most = favorites.isEmpty ? Self.mostRows : Self.recentAboveFavorites
        let lately = recent.filter { $0 != shown }.prefix(most)
        let kept = favorites.filter { $0 != shown && !lately.contains($0) }
        return lately.map { row($0, .recent) } + kept.map { row($0, .favorite) }
    }

    /// The folders that fit, the best first; those that fit as well stay in their order.
    /// `byOwnName` leaves out those that only have fitting folders above them.
    private func fitting(_ folders: [FileItem.ID], byOwnName: Bool = false) -> [FileItem.ID] {
        folders.compactMap { id in query.fit(of: names(id)).map { (id: id, fit: $0) } }
            .filter { !byOwnName || $0.fit.isOwn }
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
