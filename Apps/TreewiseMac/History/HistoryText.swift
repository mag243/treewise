import Foundation
import TreewiseCore
import TreewiseUI

/// The texts a history shows of a commit (ADR 0153), dated as the list dates a file.
@MainActor
enum HistoryText {
    private static let formats = ItemFormats()

    /// Who made it, when, and its short hash: "Noor Vermeer · Today at 11:20 · a3f91c2".
    static func byline(of commit: GitCommit) -> String {
        [commit.author, formats.date(commit.date), commit.shortHash].joined(separator: " · ")
    }

    /// Who made it and when, for the details pane: "Noor Vermeer · Today at 11:20".
    static func shortByline(of commit: GitCommit) -> String {
        [commit.author, formats.date(commit.date)].joined(separator: " · ")
    }

    /// The band above the commit that renamed the item: its name after above, before
    /// below, "↑ Parser.swift · ↓ Reader.swift".
    static func rename(of commit: GitCommit) -> String? {
        guard let old = commit.renamedFrom, let new = commit.path else { return nil }
        return "↑ \(name(new)) · ↓ \(name(old))"
    }

    private static func name(_ path: String) -> String {
        (path as NSString).lastPathComponent
    }
}
