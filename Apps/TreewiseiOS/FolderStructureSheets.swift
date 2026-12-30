import SwiftUI
import TreewiseCore
import TreewiseUI

/// What a folder's Folder Structure ▸ asks for (ADR 0091, ADR 0099): to save the folder's
/// structure as a template, to make a template's folders in it, to copy its structure, or to
/// paste the structure copied; to follow a template; and Rename in All Years…, which corrects the templates along
/// (ADR 0139).
enum FolderStructureRequest: Identifiable {
    case save(FileItem.ID)
    case newFolders(NewFoldersRequest)
    case copy(FileItem.ID)
    /// Lets an existing folder follow a template (ADR 0199).
    case follow(FileItem, FolderTemplate)
    /// With a name typed in already, as the template bar proposes one (ADR 0211).
    case renameInAllYears(FileItem, to: String? = nil)

    var id: String {
        switch self {
        case .save(let folder): "save " + folder.rawValue
        case .newFolders(let request): "make \(request.title) " + request.place.id.rawValue
        case .copy(let folder): "copy " + folder.rawValue
        case .follow(let folder, let template): "follow \(template.id) " + folder.id.rawValue
        case .renameInAllYears(let folder, _): "rename " + folder.id.rawValue
        }
    }
}

/// The folder view's answer to Folder Structure ▸: Copy Structure reads the folder's tree at
/// once, and says why when it cannot; the others open a sheet.
@MainActor
@Observable
final class FolderStructureAsked {
    /// The sheet shown, if any.
    var shown: FolderStructureRequest? {
        didSet { if shown != nil { isCovering = true } }
    }
    /// Whether a sheet is over the folder, until it is gone from the screen.
    private(set) var isCovering = false
    /// Why the structure could not be copied, while that is said.
    var problem: String?
    /// Whether a sheet or that alert shows.
    var isPresenting: Bool { shown != nil || problem != nil }

    /// Notes that the sheet is gone from the screen.
    func sheetIsGone() { isCovering = shown != nil }

    func ask(_ request: FolderStructureRequest, browser: BrowserState) {
        guard case .copy(let folder) = request else {
            shown = request
            return
        }
        Task { await copy(folder, in: browser.fileSystem) }
    }

    private func copy(_ folder: FileItem.ID, in fileSystem: any FileSystemProviding) async {
        do {
            let item = try await fileSystem.item(at: folder)
            NameServices.templateState.copiedStructure = try await NameServices.tree(
                of: item, in: fileSystem)
        } catch let found as FolderTree.Problem {
            problem = TemplateProblemText.text(for: found)
        } catch {
            problem = String(localized: "The folder’s structure could not be read.")
        }
    }
}

/// The sheets and the alert of Folder Structure ▸, on the folder view, and what the
/// marks of its folders show, read as they show (ADR 0210).
struct FolderStructureSheets: ViewModifier {
    @Bindable var asked: FolderStructureAsked
    let browser: BrowserState
    let undoManager: UndoManager
    /// The folders shown, whose marks say what they follow.
    let folders: [FileItem.ID]

    func body(content: Content) -> some View {
        content
            .sheet(item: $asked.shown, onDismiss: asked.sheetIsGone) { request in
                switch request {
                case .save(let folder):
                    SaveTemplateSheet(folder: folder, browser: browser)
                case .newFolders(let request):
                    NewFoldersFromTemplateSheet(
                        request: request, browser: browser, undoManager: undoManager)
                case .renameInAllYears(let folder, let name):
                    RenameInAllYearsSheet(
                        folder: folder, proposedName: name, browser: browser,
                        undoManager: undoManager)
                case .follow(let folder, let template):
                    FollowTemplateSheet(
                        folder: folder, template: template, browser: browser,
                        undoManager: undoManager)
                case .copy:
                    EmptyView()
                }
            }
            .alert(
                String(localized: "The folder’s structure cannot be copied"),
                isPresented: Binding(
                    get: { asked.problem != nil }, set: { if !$0 { asked.problem = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(asked.problem ?? "")
            }
            .task { await NameServices.loadTemplates() }
            .task(id: folders) {
                NameServices.folderPatterns.look(at: folders)
            }
    }
}
