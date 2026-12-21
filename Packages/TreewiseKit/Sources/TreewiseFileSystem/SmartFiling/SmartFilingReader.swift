import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Why an add-on for filing gave no answer.
public enum SmartFilingProblem: Error, Hashable, Sendable {
    /// Its licence does not let it work, or its trial ended.
    case mayNotWork
    /// Its process could not be reached.
    case unreachable
    /// The folder could not be read.
    case folderUnreadable
    /// What would be kept passes the limit on what Smart Filing keeps (ADR 0192).
    case tooMuch
}

/// Asks an add-on for filing what one file says, with the contents the add-on needs and
/// without the file's name or folder (ADR 0059, ADR 0189).
public struct SmartFilingReader: Sendable {
    /// Builds what an add-on may see of a file: its facts and the contents asked for; nil for
    /// no file on this Mac.
    public typealias ReadContents =
        @Sendable (FileItem, Set<ModuleContentKind>, Int) async -> ContentRequest?

    let host: any AddOnHosting
    let addOnID: String
    let capabilities: SmartFilingCapabilities
    let readContents: ReadContents

    /// Creates a reader for the add-on with this id.
    public init(
        host: any AddOnHosting, addOnID: String, capabilities: SmartFilingCapabilities,
        readContents: @escaping ReadContents = Self.readingAway
    ) {
        self.host = host
        self.addOnID = addOnID
        self.capabilities = capabilities
        self.readContents = readContents
    }

    /// Reads contents away from the caller, as a PDF takes time, at the caller's priority:
    /// low while learning, high for a file the user waits for.
    public static let readingAway: ReadContents = { item, kinds, pages in
        await Task.detached(priority: Task.currentPriority) {
            NameRequestBuilder().contentRequest(for: item, neededContent: kinds, pages: pages)
        }.value
    }

    /// What `item` says; a record that says nothing for a file that cannot be read or that
    /// the add-on fails on, so that it is not tried again until it changes.
    ///
    /// - Throws: `SmartFilingProblem` when the add-on may not work or cannot be reached, and
    ///   `CancellationError`.
    public func record(of item: FileItem, licence: LicenceContext) async throws -> SmartFilingRecord
    {
        let silent = SmartFilingRecord(data: Data(), saysSomething: false)
        // The pictures take far longer to read than the text, so they wait until asked for.
        let text = capabilities.neededContent.subtracting([.pictureText])
        guard let record = try await ask(item, for: text, licence: licence) else { return silent }
        guard record.wantsPictureText, capabilities.neededContent.contains(.pictureText) else {
            return record
        }
        return try await ask(item, for: capabilities.neededContent, licence: licence) ?? record
    }

    private func ask(_ item: FileItem, for kinds: Set<ModuleContentKind>, licence: LicenceContext)
        async throws -> SmartFilingRecord?
    {
        guard var request = await readContents(item, kinds, capabilities.contentPages) else {
            return nil
        }
        // The user's words and languages are left out: a record depends on the file alone.
        request.licence = licence
        do {
            guard
                let record = try await host.smartFilingRecord(moduleID: addOnID, request: request)
            else { throw SmartFilingProblem.mayNotWork }
            return record
        } catch NameModuleHostError.unavailable {
            throw SmartFilingProblem.unreachable
        } catch is NameModuleHostError {
            return nil
        }
    }
}
