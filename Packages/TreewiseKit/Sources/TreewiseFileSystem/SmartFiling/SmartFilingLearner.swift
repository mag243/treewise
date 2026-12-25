import Foundation
import TreewiseCore
import TreewiseModuleInterface
import os

/// Brings what Treewise knows of a folder it learns from up to date (ADR 0189): it looks what
/// changed there, reads the new documents and has the add-on learn from them.
public struct SmartFilingLearner: Sendable {
    /// How many documents go in one lesson. What was learned is kept after each, so reading a
    /// large folder goes on where it was when Treewise is quit.
    static let documentsInLesson = 50

    private static let logger = Logger(subsystem: LogSubsystem.name, category: "SmartFilingLearner")

    private let reader: SmartFilingReader
    private let addOn: SmartFilingAddOn
    private let store: SmartFilingStore
    private let trees: any SmartFilingTreeReading
    private let fileSystem: any FileSystemProviding

    /// Creates a learner that keeps what it learns in `store`.
    public init(
        reader: SmartFilingReader, store: SmartFilingStore, trees: any SmartFilingTreeReading,
        fileSystem: any FileSystemProviding
    ) {
        self.reader = reader
        self.store = store
        self.trees = trees
        self.fileSystem = fileSystem
        addOn = SmartFilingAddOn(id: reader.addOnID, version: reader.capabilities.version)
    }

    /// What is known of `folder` after reading what changed there, with the tree it was read
    /// from. `found` hears that tree before a document is read, and `progress` how many of the
    /// documents to read are done.
    ///
    /// - Throws: `SmartFilingProblem`, or `CancellationError`; what was read until then is kept.
    public func learn(
        _ folder: SmartFilingFolder, licence: LicenceContext,
        found: @Sendable (SmartFilingTree) -> Void = { _ in },
        progress: @escaping @Sendable (_ done: Int, _ total: Int) -> Void = { _, _ in }
    ) async throws -> (knowledge: SmartFilingKnowledge, tree: SmartFilingTree) {
        let tree = try await tree(of: folder)
        found(tree)
        let before = await store.knowledge(ofFolder: folder.id, by: addOn)
        var knowledge = before ?? SmartFilingKnowledge(addOn: addOn)
        let source = Self.follow(folder.source, in: tree, into: &knowledge)
        let changes = SmartFilingChanges(
            from: knowledge.files, to: SmartFilingSelection(of: tree, by: source).files,
            onlyOnline: tree.onlyOnline, unreadable: tree.unreadable)
        guard !changes.isEmpty || !knowledge.isComplete else {
            if knowledge != before { try await keep(knowledge, of: folder, before: before) }
            return (knowledge, tree)
        }

        knowledge.bookmark = try? URL(fileURLWithPath: folder.path).bookmarkData()
        let toRead = changes.toRead.sorted { $0.key < $1.key }
        var rest = toRead[...]
        progress(0, toRead.count)
        repeat {
            try Task.checkCancellation()
            let batch = rest.prefix(Self.documentsInLesson)
            rest = rest.dropFirst(batch.count)
            let records = try await read(batch, in: folder, licence: licence)
            let isFirst = batch.startIndex == toRead.startIndex
            do {
                try await teach(
                    Lesson(
                        records: records, moved: isFirst ? changes.moved : [:],
                        removed: isFirst ? changes.removed : [], isLast: rest.isEmpty),
                    of: folder, to: &knowledge, licence: licence)
            } catch NameModuleHostError.tooLarge {
                throw await givingBack(before, of: folder)
            }
            try await keep(knowledge, of: folder, before: before)
            progress(toRead.count - rest.count, toRead.count)
        } while !rest.isEmpty
        return (knowledge, tree)
    }

    private func tree(of folder: SmartFilingFolder) async throws -> SmartFilingTree {
        do {
            return try await trees.tree(below: FileItem.ID(folder.path))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SmartFilingProblem.folderUnreadable
        }
    }

    /// The user's choice with the folders left out that were renamed by their new names,
    /// which `knowledge` notes (ADR 0189).
    private static func follow(
        _ source: SmartFilingSource, in tree: SmartFilingTree,
        into knowledge: inout SmartFilingKnowledge
    ) -> SmartFilingSource {
        let followed = SmartFilingLeftOutRenames.follow(
            source, in: tree, known: knowledge.leftOutFolders ?? [:])
        knowledge.leftOutFolders = followed.known
        knowledge.followedSource = followed.source == source ? nil : followed.source
        return followed.source
    }

    /// Keeps what was learned so far.
    private func keep(
        _ knowledge: SmartFilingKnowledge, of folder: SmartFilingFolder,
        before: SmartFilingKnowledge?
    ) async throws {
        do {
            try await store.keep(knowledge, forFolder: folder.id)
        } catch SmartFilingProblem.tooMuch {
            throw await givingBack(before, of: folder)
        } catch {
            // What was learned still works until Treewise quits.
            Self.logger.error("Knowledge not kept: \(error.localizedDescription)")
        }
    }

    /// Past the limit, a folder new to the store is not kept at all, not a part of it, and
    /// one kept before keeps what it had: a lower limit removes nothing (ADR 0192).
    private func givingBack(_ before: SmartFilingKnowledge?, of folder: SmartFilingFolder) async
        -> SmartFilingProblem
    {
        if let before {
            try? await store.keep(before, forFolder: folder.id)
        } else {
            await store.remove(folder: folder.id)
        }
        return .tooMuch
    }

    /// A document that was read.
    private struct ReadDocument {
        let number: Int
        let file: SmartFilingFile
        let record: SmartFilingRecord
    }

    private struct Lesson {
        let records: [ReadDocument]
        let moved: [Int: SmartFilingFile]
        let removed: [Int]
        let isLast: Bool
    }

    private func teach(
        _ lesson: Lesson, of folder: SmartFilingFolder, to knowledge: inout SmartFilingKnowledge,
        licence: LicenceContext
    ) async throws {
        let added =
            lesson.records.map { Self.document($0.number, $0.file, $0.record) }
            + lesson.moved.sorted { $0.key < $1.key }.map { Self.document($0.key, $0.value, nil) }
        let learned: SmartFilingLearned?
        do {
            learned = try await reader.host.smartFilingLearned(
                moduleID: addOn.id,
                lesson: SmartFilingLesson(
                    memory: knowledge.memory,
                    folderName: (folder.path as NSString).lastPathComponent, added: added,
                    removed: lesson.removed, isLast: lesson.isLast, licence: licence))
        } catch is CancellationError {
            throw CancellationError()
        } catch NameModuleHostError.tooLarge {
            throw NameModuleHostError.tooLarge
        } catch {
            Self.logger.error("A lesson failed: \(String(describing: error))")
            throw SmartFilingProblem.unreachable
        }
        guard let learned else { throw SmartFilingProblem.mayNotWork }
        knowledge.memory = learned.memory
        knowledge.report = learned.report ?? knowledge.report
        knowledge.isComplete = lesson.isLast
        for number in lesson.removed {
            knowledge.files[number] = nil
            knowledge.silent.remove(number)
        }
        knowledge.files.merge(lesson.moved) { _, moved in moved }
        for read in lesson.records {
            knowledge.files[read.number] = read.file
            if read.record.saysSomething {
                knowledge.silent.remove(read.number)
            } else {
                knowledge.silent.insert(read.number)
            }
        }
    }

    private static func document(
        _ number: Int, _ file: SmartFilingFile, _ record: SmartFilingRecord?
    )
        -> FiledDocument
    {
        FiledDocument(
            number: number, name: (file.name as NSString).deletingPathExtension,
            folders: file.folders, record: record)
    }

    /// Reads documents, a few at a time.
    private func read(
        _ files: ArraySlice<(key: Int, value: SmartFilingFile)>, in folder: SmartFilingFolder,
        licence: LicenceContext
    ) async throws -> [ReadDocument] {
        try await withThrowingTaskGroup(
            of: ReadDocument?.self
        ) { group in
            var waiting = files.makeIterator()
            let readNext = { (group: inout ThrowingTaskGroup<ReadDocument?, any Error>) in
                guard let (number, file) = waiting.next() else { return }
                group.addTask {
                    let path = ([folder.path] + file.folders + [file.name]).joined(separator: "/")
                    // A file gone since the folder was listed is found missing next time.
                    guard let item = try? await fileSystem.item(at: FileItem.ID(path)) else {
                        return nil
                    }
                    return ReadDocument(
                        number: number, file: file,
                        record: try await reader.record(of: item, licence: licence))
                }
            }
            for _ in 0..<ContentExtractor.documentsAtOnce { readNext(&group) }
            var read: [ReadDocument] = []
            while let one = try await group.next() {
                try Task.checkCancellation()
                if let one { read.append(one) }
                readNext(&group)
            }
            return read.sorted { $0.number < $1.number }
        }
    }
}
