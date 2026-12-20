/// What changed below a folder the user pointed at since it was last read (ADR 0189): a file
/// is read once, and one renamed or put in another folder is only given its new place.
public struct SmartFilingChanges: Hashable, Sendable {
    /// The files to read, new or changed, by their numbers.
    public let toRead: [Int: SmartFilingFile]
    /// The files with a new name or folder, by their numbers.
    public let moved: [Int: SmartFilingFile]
    /// The numbers of the files that are gone.
    public let removed: [Int]

    /// Whether nothing changed.
    public var isEmpty: Bool { toRead.isEmpty && moved.isEmpty && removed.isEmpty }

    /// What there is to do to go by the files `found` now in place of those `known` by number. A new file gets a
    /// number above all known ones.
    ///
    /// - Parameters:
    ///   - onlyOnline: The files found that are not on this Mac: reading one would download
    ///     it, so a new or changed one waits.
    ///   - unreadable: The folders that could not be read: what is known of them stays.
    public init(
        from known: [Int: SmartFilingFile], to found: [SmartFilingFile],
        onlyOnline: Set<SmartFilingFile.Key> = [], unreadable: [[String]] = []
    ) {
        var numbers: [SmartFilingFile.Key: Int] = [:]
        for (number, file) in known { numbers[file.key] = number }
        var next = (known.keys.max() ?? 0) + 1
        var toRead: [Int: SmartFilingFile] = [:]
        var moved: [Int: SmartFilingFile] = [:]
        var seen: Set<SmartFilingFile.Key> = []
        for file in found where seen.insert(file.key).inserted {
            guard let number = numbers[file.key], let before = known[number] else {
                if !onlyOnline.contains(file.key) {
                    toRead[next] = file
                    next += 1
                }
                continue
            }
            if !file.hasContents(of: before) {
                if !onlyOnline.contains(file.key) { toRead[number] = file }
            } else if file != before {
                moved[number] = file
            }
        }
        self.toRead = toRead
        self.moved = moved
        removed =
            known.filter { _, file in
                !seen.contains(file.key) && !unreadable.contains { file.folders.starts(with: $0) }
            }.keys.sorted()
    }
}
