import Foundation
import TreewiseCore

/// The words of a pattern's question and saving it elsewhere, shared by both apps (ADR 0198).
extension SaveToTemplateModel {
    /// The most folders named one by one.
    private static let mostNamed = 3

    /// Which other folders change along with the template and which keep their own pattern.
    public var reach: String { Self.reach(following: following, own: own) }

    /// Which folders change along with a template and which keep their own pattern.
    public static func reach(following: [FileItem.ID], own: [FileItem.ID]) -> String {
        var text =
            following.isEmpty
            ? String(localized: "No other folder follows it.", bundle: .module)
            : String(localized: "Also changes \(named(following)).", bundle: .module)
        if !own.isEmpty {
            text +=
                " "
                + (own.count == 1
                    ? String(localized: "\(named(own)) keeps its own pattern.", bundle: .module)
                    : String(localized: "\(named(own)) keep their own patterns.", bundle: .module))
        }
        return text
    }

    /// The folders by name with the one they are in, as `2025 › Tax`, or how many there are.
    private static func named(_ folders: [FileItem.ID]) -> String {
        guard folders.count <= mostNamed else {
            return String(localized: "\(folders.count) folders", bundle: .module)
        }
        return folders.map { folder in
            "“" + folder.rawValue.split(separator: "/").suffix(2).joined(separator: " › ") + "”"
        }.formatted(.list(type: .and))
    }
}

@MainActor
extension PatternQuestion {
    /// Saves the pattern to the template, or in the years checked, with one Undo.
    public func save(
        templates: FolderTemplatesModel, settings: any FolderSettingsStoring,
        undoManager: UndoManager?
    ) async {
        switch self {
        case .template(let model):
            await model.save(templates: templates, settings: settings, undoManager: undoManager)
        case .years(let model):
            await model.save(settings: settings, undoManager: undoManager)
        }
    }
}
