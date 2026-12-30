import Foundation
import TreewiseCore

/// Checks that no reading of Treewise makes a provider keep a copy of a package, as an app is,
/// in a test version (plan M25, ADR 0219). It reads one folder in steps, from the least to all that Treewise
/// reads, and after each step looks for items that were not there before.
struct CloudPackageTest {
    /// The folder it reads, which the user makes at the top of the drive.
    static let folderName = "Treewise Test"

    /// What a step found.
    struct Finding: Sendable {
        let step: String
        let time: Duration
        /// The names that came since the step before.
        let new: [String]
    }

    private struct Step: Sendable {
        let name: String
        let run: @Sendable (URL) async -> Void
    }

    /// What Treewise asks of each item in a cloud folder, one at a time. Whether it is a
    /// package and what its kind is called are not among them: those made copies.
    private static let keys: [(name: String, key: URLResourceKey)] = [
        ("is a folder", .isDirectoryKey), ("is a file", .isRegularFileKey),
        ("is a link", .isSymbolicLinkKey), ("is a volume", .isVolumeKey),
        ("date changed", .contentModificationDateKey), ("date made", .creationDateKey),
        ("date added", .addedToDirectoryDateKey), ("size", .fileSizeKey),
        ("hidden", .isHiddenKey),
    ]

    /// How many steps there are: the names, each key, and three more.
    static var stepCount: Int { keys.count + 4 }

    let folder: URL
    /// How long a copy gets to appear after a step.
    let wait: Duration
    /// Reads the folder as Treewise does.
    let read: @Sendable () async -> Void

    /// Runs the steps in turn and gives `tell` what each found. Cancelled, it stops after the
    /// step under way.
    func run(_ tell: @MainActor (Finding) -> Void) async {
        var before = Self.names(in: folder)
        for step in steps where !Task.isCancelled {
            let time = await ContinuousClock().measure { await step.run(folder) }
            try? await Task.sleep(for: wait)
            let now = Self.names(in: folder)
            await tell(Finding(step: step.name, time: time, new: now.subtracting(before).sorted()))
            before = now
        }
    }

    /// The names in `folder`, which the system gives without asking anything of the items.
    static func names(in folder: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }

    private var steps: [Step] {
        let single = Self.keys.map { name, key in
            Step(name: name) { folder in
                // A new URL each time, as a URL keeps the values it read.
                for item in Self.names(in: folder) {
                    _ = try? folder.appendingPathComponent(item).resourceValues(forKeys: [key])
                }
            }
        }
        let all = Self.keys.map(\.key)
        return [Step(name: "names") { _ = Self.names(in: $0) }] + single + [
            Step(name: "listing with all of these") {
                _ = try? FileManager.default.contentsOfDirectory(
                    at: $0, includingPropertiesForKeys: all)
            },
            Step(name: "as Treewise reads it") { _ in await read() },
            Step(name: "what is in each package") { folder in
                for item in Self.names(in: folder) {
                    _ = Self.names(in: folder.appendingPathComponent(item))
                }
            },
        ]
    }
}
