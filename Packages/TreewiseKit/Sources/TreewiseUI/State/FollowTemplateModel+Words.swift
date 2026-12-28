import Foundation
import TreewiseCore

/// What Follow Template says in its sheet, in both apps (ADR 0199).
extension FollowTemplateModel {
    /// The question the sheet asks.
    public var question: String {
        String(localized: "Let “\(folder.name)” follow “\(template.name)”?", bundle: .module)
    }

    /// What following changes for the folder, what it lacks, and the template it stops
    /// following.
    public var notes: [String] {
        var notes = [effect]
        if !lacking.isEmpty {
            let names = lacking.map { "“\($0.joined(separator: " › "))”" }
                .formatted(.list(type: .and))
            notes.append(
                String(
                    localized: "It does not have \(names). No folder is created.", bundle: .module))
        }
        if let followed {
            notes.append(
                String(
                    localized: "It follows “\(followed.name)” now, and stops doing so.",
                    bundle: .module))
        }
        return notes
    }

    private var effect: String {
        var parts: [String] = []
        if !getting.isEmpty {
            parts.append(
                String(
                    localized: "The template’s pattern goes to \(Self.quoted(getting)).",
                    bundle: .module))
        }
        if !keepingOwn.isEmpty { parts.append(Self.keeping(keepingOwn) + ".") }
        parts.append(
            String(
                localized: "When the template’s patterns change, this folder changes along.",
                bundle: .module))
        return parts.joined(separator: " ")
    }

    fileprivate static func keeping(_ folders: [String]) -> String {
        String(localized: "Own pattern stays: \(quoted(folders))", bundle: .module)
    }

    private static func quoted(_ folders: [String]) -> String {
        folders.map { "“\($0)”" }.formatted(.list(type: .and))
    }
}

extension FoldersThatFit.Place {
    /// The folders in it that keep a pattern of their own; nil when none does.
    @MainActor public var note: String? {
        keepingOwn.isEmpty ? nil : FollowTemplateModel.keeping(keepingOwn)
    }
}
