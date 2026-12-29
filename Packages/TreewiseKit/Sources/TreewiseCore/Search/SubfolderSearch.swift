/// Walks through a folder and everything below it for what meets a search (ADR 0202):
/// breadth first, so what is near comes first, and telling what it found as it goes.
public struct SubfolderSearch: Sendable {
    /// What was found since the last time it told.
    public struct Found: Sendable {
        /// The items found.
        public var items: [FileItem] = []
        /// Whether the search ended at the most it shows, with more to be found.
        public var isCutShort = false
        /// Whether `items` is everything found so far, in place of what was told before.
        public var isWhole = false
    }

    /// The most results a search shows, about what a list still sorts at once.
    public static let mostResults = 10_000
    /// How often it tells what it found, so a list is not drawn again for every folder.
    public static let standardInterval = Duration.milliseconds(250)

    private let fileSystem: any FileSystemProviding
    private let interval: Duration
    private let most: Int

    /// Creates a search of `fileSystem` that tells what it found once in every `interval`
    /// and ends at `most` results.
    public init(
        fileSystem: any FileSystemProviding, interval: Duration = Self.standardInterval,
        most: Int = Self.mostResults
    ) {
        self.fileSystem = fileSystem
        self.interval = interval
        self.most = most
    }

    /// What meets `matcher` in `folder` and below it, and ends when all was looked at.
    /// Folders that cannot be read are passed over; hidden items count and are gone into
    /// only with `includesHidden`. Archives, packages, symbolic links and other volumes are
    /// not gone into, but This Mac's volumes are. Ending the iteration stops the walk.
    public func results(
        below folder: FileItem.ID, matching matcher: SearchMatcher, includesHidden: Bool
    ) -> AsyncStream<Found> {
        AsyncStream { continuation in
            let walk = Task.detached(priority: .userInitiated) {
                await self.walk(
                    from: folder, matching: matcher, includesHidden: includesHidden
                ) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in walk.cancel() }
        }
    }

    private func walk(
        from start: FileItem.ID, matching matcher: SearchMatcher, includesHidden: Bool,
        tell: (Found) -> Void
    ) async {
        let clock = ContinuousClock()
        var lastTold = clock.now
        var count = 0
        var found = Found()
        var level = [start]
        while !level.isEmpty {
            var below: [FileItem.ID] = []
            for folder in level {
                if Task.isCancelled { return }
                let all = (try? await fileSystem.contents(of: folder)) ?? []
                for item in all.sorted(by: { $0.id.rawValue < $1.id.rawValue })
                where includesHidden || !item.isHidden {
                    if goesInto(item, from: folder) { below.append(item.id) }
                    guard matcher.matches(item) else { continue }
                    guard count < most else {
                        found.isCutShort = true
                        return tell(found)
                    }
                    count += 1
                    found.items.append(item)
                }
                if !found.items.isEmpty, clock.now - lastTold >= interval {
                    tell(found)
                    found = Found()
                    lastTold = clock.now
                }
            }
            level = below
        }
        tell(found)
    }

    /// Another volume shown inside a folder, as below `/Volumes`, would be walked twice from
    /// the startup disk; from This Mac the volumes are what there is.
    private func goesInto(_ item: FileItem, from folder: FileItem.ID) -> Bool {
        item.isContainer && (item.kind != .volume || folder == .computer)
    }
}
