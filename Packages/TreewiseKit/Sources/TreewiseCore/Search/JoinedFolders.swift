/// Several finders as one: it tells what any of them found as it comes, and ends when all
/// have.
public struct JoinedFolders: FolderFinding {
    private let finders: [any FolderFinding]

    /// Joins `finders`, whose folders come in their order.
    public init(_ finders: [any FolderFinding]) { self.finders = finders }

    public func folders(matching query: FolderQuery) async -> [FileItem.ID] {
        var found: [FileItem.ID] = []
        for await all in results(matching: query) { found = all }
        return found
    }

    public func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]> {
        let answers = finders.map { $0.results(matching: query) }
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let parts = Parts(count: answers.count, continuation: continuation)
            let joining = Task {
                await withTaskGroup(of: Void.self) { group in
                    for (index, answer) in answers.enumerated() {
                        group.addTask {
                            for await found in answer { await parts.set(found, at: index) }
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in joining.cancel() }
        }
    }

    /// What each finder told last. An actor, so an older whole never follows a newer one.
    private actor Parts {
        private var found: [[FileItem.ID]]
        private let continuation: AsyncStream<[FileItem.ID]>.Continuation

        init(count: Int, continuation: AsyncStream<[FileItem.ID]>.Continuation) {
            found = Array(repeating: [], count: count)
            self.continuation = continuation
        }

        func set(_ ids: [FileItem.ID], at index: Int) {
            found[index] = ids
            var seen: Set<FileItem.ID> = []
            continuation.yield(found.joined().filter { seen.insert($0).inserted })
        }
    }
}
