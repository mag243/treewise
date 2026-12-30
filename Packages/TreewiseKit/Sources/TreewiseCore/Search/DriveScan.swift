import Foundation

/// One reading of a whole drive with its times, for the measurement of cloud drives in a
/// test version (plan M25). It keeps nothing and leaves the drive's `FolderCatalog` alone.
public struct DriveScan: Sendable {
    /// How long the whole reading took.
    public let duration: Duration
    /// How many folders could not be read.
    public let failures: Int
    /// What is in each folder that was read.
    public let listings: [FileItem.ID: Set<FileItem.ID>]
    /// The reading of each folder in the order they ended, those that failed too.
    public let readings: [Reading]

    /// How long one folder took.
    public struct Reading: Sendable {
        public let folder: FileItem.ID
        /// How many items the folder holds; 0 when it could not be read.
        public let items: Int
        /// When it began, from the start of the scan.
        public let start: Duration
        public let time: Duration
    }

    /// The share of the folders that counts as most, in `mostReadAfter`.
    private static let most = 0.99

    /// How many folders were read.
    public var folders: Int { listings.count }
    /// How many items those folders hold.
    public var items: Int { listings.values.reduce(0) { $0 + $1.count } }
    public var medianReading: Duration {
        readings.map(\.time).sorted().dropFirst(readings.count / 2).first ?? .zero
    }
    /// The time of all readings together, more than `duration` when several run at a time.
    public var readingInAll: Duration { readings.reduce(.zero) { $0 + $1.time } }
    /// When 99 of every 100 folders were read.
    public var mostReadAfter: Duration {
        let ends = readings.map { $0.start + $0.time }.sorted()
        return ends.prefix(Int((Double(ends.count) * Self.most).rounded(.up))).last ?? .zero
    }

    /// The `count` folders that took longest, the slowest first.
    public func slowest(_ count: Int) -> [Reading] {
        Array(readings.sorted { $0.time > $1.time }.prefix(count))
    }

    /// The items not there at `earlier`, of the folders that both scans read.
    public func new(since earlier: DriveScan) -> Set<FileItem.ID> {
        listings.reduce(into: []) { new, listing in
            guard let before = earlier.listings[listing.key] else { return }
            new.formUnion(listing.value.subtracting(before))
        }
    }

    /// Reads `root` and all folders below it, `width` at a time and the nearest first.
    /// `progress` hears how many folders were read. Cancelled, it returns what it has.
    ///
    /// Precondition: `width` is at least 1.
    public static func run(
        root: FileItem.ID, width: Int, includesHidden: Bool,
        read: @escaping FolderCatalog.Reading,
        progress: @Sendable (Int) async -> Void = { _ in }
    ) async -> DriveScan {
        precondition(width >= 1, "width is at least 1")
        let started = ContinuousClock.now
        var waiting = [root]
        var next = 0
        var failures = 0
        var listings: [FileItem.ID: Set<FileItem.ID>] = [:]
        var readings: [Reading] = []
        await withTaskGroup(of: (Reading, [FileItem]?).self) { group in
            func readNext() {
                guard next < waiting.count, !Task.isCancelled else { return }
                let folder = waiting[next]
                next += 1
                group.addTask { await time(folder, since: started, read) }
            }
            readNext()
            var underWay = 1
            while let (reading, items) = await group.next() {
                underWay -= 1
                readings.append(reading)
                if let items {
                    listings[reading.folder] = Set(items.map(\.id))
                    waiting += items.filter {
                        FolderListings.goesInto($0, includesHidden: includesHidden)
                    }.map(\.id)
                } else {
                    failures += 1
                }
                while underWay < width, next < waiting.count, !Task.isCancelled {
                    readNext()
                    underWay += 1
                }
                await progress(listings.count)
            }
        }
        return DriveScan(
            duration: ContinuousClock.now - started, failures: failures, listings: listings,
            readings: readings)
    }

    private static func time(
        _ folder: FileItem.ID, since start: ContinuousClock.Instant,
        _ read: FolderCatalog.Reading
    ) async -> (Reading, [FileItem]?) {
        let began = ContinuousClock.now
        let items = try? await read(folder)
        let reading = Reading(
            folder: folder, items: items?.count ?? 0, start: began - start,
            time: ContinuousClock.now - began)
        return (reading, items)
    }
}
