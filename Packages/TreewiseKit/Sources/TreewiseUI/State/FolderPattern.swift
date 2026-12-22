import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

/// The pattern a folder's names follow, for the details pane (ADR 0195).
public struct FolderPattern: Hashable, Sendable {
    /// The pattern as it is written, nil for a folder without one.
    public let text: String?
    /// Where the pattern comes from, or why there is none, in the overview's words.
    public let origin: String
}

extension BrowserState {
    /// The pattern of `folder`, its own or else the one recognized in its names, without
    /// opening a file there; nil where no add-on for names works or the folder cannot be read.
    public func pattern(
        ofFolder id: FileItem.ID, host: any AddOnHosting, store: any FolderSettingsStoring
    ) async -> FolderPattern? {
        guard let folder = try? await fileSystem.item(at: id),
            let review = await makeNameReview(of: [], in: folder, host: host, store: store)
        else { return nil }
        await review.readPatterns()
        return review.startProblem == nil ? review.patternOfFolder : nil
    }
}

extension NameReviewModel {
    /// The folder's own or recognized pattern in the first add-on that has one, and else why
    /// the first has none; an add-on's default is no pattern of the folder.
    fileprivate var patternOfFolder: FolderPattern? {
        let on = modules.filter(\.isOn)
        if let module = on.first(where: {
            $0.template != nil && [.kept, .derived].contains($0.origin)
        }) {
            return FolderPattern(
                text: module.templateText, origin: NameReviewText.origin(of: module))
        }
        return on.first.map {
            FolderPattern(text: nil, origin: NameReviewText.withoutPattern($0))
        }
    }
}
