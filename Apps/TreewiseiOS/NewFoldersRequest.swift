import Foundation
import TreewiseCore
import TreewiseUI

/// What the sheet New Folders from Template makes, from the menu, the clipboard's structure
/// or the template bar's offer (ADR 0091, ADR 0099, ADR 0211).
struct NewFoldersRequest {
    /// Where the folders go.
    enum Place {
        /// In the folder; a template rooted at `{year}` fills a year's folder itself.
        case chosen(FileItem.ID)
        /// The folder is filled under its own name.
        case filling(FileItem)

        var id: FileItem.ID {
            switch self {
            case .chosen(let folder): folder
            case .filling(let folder): folder.id
            }
        }
    }

    let title: String
    /// The title where the width is compact, as on an iPhone, where the long one is cut off.
    let shortTitle: String
    let tree: FolderTree
    /// The saved template the folders come from; nil for a structure pasted or a year's.
    var template: FolderTemplate?
    let place: Place
    /// The year's folder the tree was read from, whose templates the folder made takes on
    /// (ADR 0141).
    var yearBefore: FileItem.ID?

    /// The folders of a template, chosen in the menu of `folder`.
    static func template(_ template: FolderTemplate, in folder: FileItem.ID) -> Self {
        Self(
            title: String(localized: "New Folders from “\(template.name)”"),
            shortTitle: String(localized: "New Folders"), tree: template.root,
            template: template, place: .chosen(folder))
    }

    /// The structure copied, pasted into `folder`.
    static func pasted(_ tree: FolderTree, in folder: FileItem.ID) -> Self {
        Self(
            title: String(localized: "Paste the Structure of “\(tree.name)”"),
            shortTitle: String(localized: "Paste Structure"), tree: tree,
            place: .chosen(folder))
    }

    /// The folders the bar offers in an empty folder; nil when last year's cannot be read.
    @MainActor
    static func offered(_ offer: TemplateBarModel.Offer, in browser: BrowserState) async -> Self? {
        let title = String(localized: "Create the Folders of \(offer.source.name)")
        let shortTitle = String(localized: "New Folders")
        switch offer.source {
        case .template(let template):
            return Self(
                title: title, shortTitle: shortTitle, tree: template.root, template: template,
                place: .filling(offer.folder))
        case .yearBefore(let id):
            guard let tree = await NameServices.recognized(id, in: browser.fileSystem) else {
                return nil
            }
            return Self(
                title: title, shortTitle: shortTitle, tree: tree,
                place: .filling(offer.folder), yearBefore: id)
        }
    }

    /// The folders of the year before that a year's folder lacks.
    @MainActor
    static func missing(_ offer: TemplateBarModel.MissingOffer) -> Self {
        let name = TemplateBarModel.name(of: offer.yearBefore)
        return Self(
            title: String(localized: "Add the Missing Folders of \(name)"),
            shortTitle: String(localized: "New Folders"), tree: offer.missing.tree,
            place: .filling(offer.folder), yearBefore: offer.yearBefore)
    }
}
