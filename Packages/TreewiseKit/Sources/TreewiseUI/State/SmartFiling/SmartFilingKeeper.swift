import Foundation
import Observation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import os

/// Smart Filing across the app (ADR 0185 to ADR 0189): the folders Treewise learns from, read in the
/// background and kept up to date, the folders it watches, and the proposals that are ready
/// there. Without an add-on for filing that is on and may work it does nothing and has nothing
/// to show.
@MainActor
@Observable
public final class SmartFilingKeeper {
    static let logger = Logger(subsystem: LogSubsystem.name, category: "SmartFilingKeeper")

    /// A folder Treewise learns from, and how far it is.
    public struct Learned: Identifiable, Hashable, Sendable {
        /// What is being done with the folder.
        public enum Status: Hashable, Sendable {
            /// It waits for its turn.
            case waiting
            /// Its documents are read.
            case reading(done: Int, of: Int)
            /// What is there was read.
            case ready
            /// It could not be read.
            case failed(SmartFilingProblem)
        }

        /// The folder and what of it is read.
        public internal(set) var folder: SmartFilingFolder
        /// How far it is.
        public internal(set) var status = Status.waiting
        /// What is known of it.
        public internal(set) var knowledge: SmartFilingKnowledge?
        /// What was below it when it was last read.
        public internal(set) var tree: SmartFilingTree?
        /// How many bytes are kept of it (ADR 0192).
        public internal(set) var kept = 0

        public var id: String { folder.id }
    }

    /// The add-on for filing, nil without one that is on and may work.
    public internal(set) var addOn: AddOnDescription?
    /// The folders Treewise learns from.
    public internal(set) var learned: [Learned] = []
    /// The folders it watches.
    public internal(set) var watched: [WatchedFolder] = []
    /// How many bytes may be kept of all folders on this Mac (ADR 0192).
    public internal(set) var limit = SmartFilingStore.usualLimit
    /// How many bytes are kept of all folders.
    public var keptInAll: Int { learned.reduce(0) { $0 + $1.kept } }
    /// The proposals that are ready in the watched folders, by file.
    public internal(set) var proposals: [FileItem.ID: SmartFilingProposal] = [:]
    /// What the user was told when asking where files belong, by file, so an answer whose
    /// folder goes is asked again (owner, 2026-12-21).
    public internal(set) var answers: [FileItem.ID: SmartFilingProposal] = [:]

    /// Whether filing has anything to show: there is an add-on for it, on and allowed to work.
    public var isWorking: Bool { addOn != nil }

    @ObservationIgnored let dependencies: SmartFilingDependencies
    /// The folders that wait to be read, by id.
    @ObservationIgnored var queue: [String] = []
    /// The folder being read now.
    @ObservationIgnored var folderRead: String?
    @ObservationIgnored var learning: Task<Void, Never>?
    /// Following changes below each folder learned from, by its id and path.
    @ObservationIgnored var following: [SmartFilingFolderKey: Task<Void, Never>] = [:]
    /// Looking at the watched folders, by path.
    @ObservationIgnored var watching: [String: Task<Void, Never>] = [:]
    /// What files outside the folders learned from say, so each is read once.
    @ObservationIgnored var records: [SmartFilingFile.Key: KnownRecord] = [:]
    @ObservationIgnored var looking: Task<Void, Never>?
    @ObservationIgnored var looksAgain = false
    @ObservationIgnored var checking: Task<Void, Never>?
    @ObservationIgnored var checksAgain = false
    /// Whether the next check asks every answer again, not only those that lost a folder.
    @ObservationIgnored var isAskingAll = false
    /// How often the folders of the proposals were looked at, for tests to wait on.
    @ObservationIgnored var placeChecks = 0

    /// What a file said, with the size and date it had then.
    struct KnownRecord {
        let size: Int64
        let modified: Date
        let record: SmartFilingRecord
    }

    /// Creates a keeper; `refresh()` starts it.
    public init(dependencies: SmartFilingDependencies) {
        self.dependencies = dependencies
    }

    /// Looks whether an add-on for filing is there, on and allowed to work, and starts or
    /// stops by that. The app asks when it starts, when the add-ons or their licences change,
    /// and when folders' settings came in from another device.
    public func refresh() async {
        let found = await workingAddOn()
        addOn = found
        guard found != nil else { return stop() }
        await loadFolders()
        watched = await dependencies.watched.all()
        startWatching()
        look()
    }

    /// Stops reading and watching, and has nothing to show. What was learned stays kept, for
    /// when the add-on works again; only taking a folder off the list removes it (ADR 0187).
    func stop() {
        learning?.cancel()
        learning = nil
        looking?.cancel()
        looking = nil
        checking?.cancel()
        checking = nil
        for task in following.values { task.cancel() }
        for task in watching.values { task.cancel() }
        (following, watching, queue) = ([:], [:], [])
        (learned, watched, proposals, answers, records) = ([], [], [:], [:], [:])
    }

    /// Waits until nothing waits to be read or looked at.
    public func settle() async {
        while learning != nil || looking != nil || checking != nil {
            await learning?.value
            await looking?.value
            await checking?.value
        }
    }

    private func workingAddOn() async -> AddOnDescription? {
        guard let all = try? await dependencies.host.availableModules(),
            let found = all.first(where: { $0.filing != nil }),
            dependencies.isOn(found.id)
        else { return nil }
        do {
            let state = try await dependencies.host.licenceState(
                moduleID: found.id, licence: dependencies.licence())
            // An add-on without a state needs no licence.
            return state?.mayWork ?? true ? found : nil
        } catch {
            return nil
        }
    }

    var reader: SmartFilingReader? {
        guard let addOn, let capabilities = addOn.filing else { return nil }
        return SmartFilingReader(
            host: dependencies.host, addOnID: addOn.id, capabilities: capabilities,
            readContents: dependencies.readContents)
    }

    var trees: SmartFilingTreeReader? {
        addOn?.filing.map {
            SmartFilingTreeReader(
                fileSystem: dependencies.fileSystem, contentTypes: $0.contentTypes)
        }
    }
}

/// A folder learned from at the place it is.
struct SmartFilingFolderKey: Hashable {
    let id: String
    let path: String

    init(_ folder: SmartFilingFolder) {
        id = folder.id
        path = folder.path
    }
}
