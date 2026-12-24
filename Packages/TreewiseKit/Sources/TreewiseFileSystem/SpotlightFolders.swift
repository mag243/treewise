#if os(macOS)
    import Foundation
    import TreewiseCore

    /// Finds folders through Spotlight's index, which macOS keeps (ADR 0205). A drive that is
    /// not indexed has none.
    public struct SpotlightFolders: FolderFinding {
        /// The most results looked at, so a piece many names hold does not hold up the field.
        private static let mostResults = 5000
        private static let folderType = "public.folder"
        private static let typeKey = "kMDItemContentType"

        private let locations: LocalFileSystem.Locations
        private let cloudFolders: @Sendable () async -> [String]

        /// - Parameters:
        ///   - locations: the home folder and the mounted volumes.
        ///   - cloudFolders: the paths of the cloud folders the sidebar has.
        public init(
            locations: LocalFileSystem.Locations = .system,
            cloudFolders: @escaping @Sendable () async -> [String]
        ) {
            self.locations = locations
            self.cloudFolders = cloudFolders
        }

        public func folders(matching query: FolderQuery) async -> [FileItem.ID] {
            guard let predicate = Self.predicate(for: query) else { return [] }
            let places = await places()
            let found = await SpotlightSearch(
                predicate, in: places.roots, most: Self.mostResults
            ).paths()
            // The index gives what is in a place; the place itself is added here.
            let roots = places.roots.filter {
                query.isSearched(in: ($0 as NSString).lastPathComponent)
            }
            var seen: Set<String> = []
            return (roots + found.filter(places.offers)).filter { seen.insert($0).inserted }
                .map { FileItem.ID($0) }
        }

        private func places() async -> FolderSearchPlaces {
            let names = try? FileManager.default.contentsOfDirectory(
                at: locations.home, includingPropertiesForKeys: [.isDirectoryKey],
                options: .skipsHiddenFiles
            ).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            return FolderSearchPlaces(
                home: locations.home.path, homeFolders: (names ?? []).map(\.lastPathComponent),
                cloud: await cloudFolders(), volumes: locations.mountedVolumes().map(\.path))
        }

        /// Folders whose name holds one of the pieces, or nil without one worth searching.
        /// Spotlight raises an exception for a compound of a single part, so one piece
        /// stands by itself.
        static func predicate(for query: FolderQuery) -> NSPredicate? {
            let names = query.searchedPieces.map { piece in
                NSPredicate(
                    format: "%K LIKE[cd] %@", NSMetadataItemFSNameKey, "*\(escaped(piece))*")
            }
            guard let first = names.first else { return nil }
            let name =
                names.count == 1 ? first : NSCompoundPredicate(orPredicateWithSubpredicates: names)
            return NSCompoundPredicate(andPredicateWithSubpredicates: [
                NSPredicate(format: "%K == %@", typeKey, folderType), name,
            ])
        }

        /// `piece` with what means something in a pattern taken as it is.
        private static func escaped(_ piece: String) -> String {
            piece.reduce(into: "") { text, character in
                if "\\*?".contains(character) { text.append("\\") }
                text.append(character)
            }
        }
    }

    /// One search of Spotlight's index, ended when its task is cancelled.
    @MainActor
    private final class SpotlightSearch {
        private let query = NSMetadataQuery()
        private let most: Int
        private var observer: (any NSObjectProtocol)?
        private var continuation: CheckedContinuation<Void, Never>?

        init(_ predicate: NSPredicate, in roots: [String], most: Int) {
            self.most = most
            query.predicate = predicate
            query.searchScopes = roots
        }

        func paths() async -> [String] {
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    self.continuation = continuation
                    observer = NotificationCenter.default.addObserver(
                        forName: .NSMetadataQueryDidFinishGathering, object: query, queue: .main
                    ) { [weak self] _ in MainActor.assumeIsolated { self?.end() } }
                    if Task.isCancelled || !query.start() { end() }
                }
            } onCancel: {
                Task { @MainActor in self.end() }
            }
            guard !Task.isCancelled else { return [] }
            query.disableUpdates()
            return (0..<min(query.resultCount, most)).compactMap { index in
                (query.result(at: index) as? NSMetadataItem)?
                    .value(forAttribute: NSMetadataItemPathKey) as? String
            }
        }

        private func end() {
            query.stop()
            observer.map(NotificationCenter.default.removeObserver)
            observer = nil
            continuation?.resume()
            continuation = nil
        }
    }
#endif
