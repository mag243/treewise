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
    /// How long each folder took, those that failed too.
    public let readTimes: [Duration]

    /// How many folders were read.
    public var folders: Int { listings.count }
    /// How many items those folders hold.
    public var items: Int { listings.values.reduce(0) { $0 + $1.count } }
    public var medianReading: Duration {
        readTimes.sorted().dropFirst(readTimes.count / 2).first ?? .zero
    }
    public var slowestReading: Duration { readTimes.max() ?? .zero }
    /// The time of all readings together, more than `duration` when several run at a time.
    public var readingInAll: Duration { readTimes.reduce(.zero, +) }

    /// The items not there at `earlier`, of the folders that both scans read.
    public func new(since earlier: DriveScan) -> Set<FileItem.ID> {
        listings.reduce(into: []) { new, listing in
            guard let before = earlier.listings[listing.key] else { return }
            new.formUnion(listing.value.subtracting(before))
        }
    }

    private struct Reading: Sendable {
        let folder: FileItem.ID
        let items: [FileItem]?
        let time: Duration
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
        var readTimes: [Duration] = []
        await withTaskGroup(of: Reading.self) { group in
            func readNext() {
                guard next < waiting.count, !Task.isCancelled else { return }
                let folder = waiting[next]
                next += 1
                group.addTask { await time(folder, read) }
            }
            readNext()
            var underWay = 1
            while let reading = await group.next() {
                underWay -= 1
                readTimes.append(reading.time)
                if let items = reading.items {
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
            readTimes: readTimes)
    }

    private static func time(
        _ folder: FileItem.ID, _ read: FolderCatalog.Reading
    ) async -> Reading {
        let started = ContinuousClock.now
        let items = try? await read(folder)
        return Reading(folder: folder, items: items, time: ContinuousClock.now - started)
    }
}
