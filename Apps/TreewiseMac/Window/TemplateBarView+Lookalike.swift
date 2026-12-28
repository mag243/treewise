import AppKit
import TreewiseCore
import TreewiseUI

/// The bar's question about a missing folder nearly named as one there (ADR 0139):
/// `“Belastingsdienst” in 2025 looks like “Belastingdienst” in 2026.` with Rename in 2025
/// to “Belastingdienst”, Rename in 2026 to “Belastingsdienst” and Add Anyway, the name in
/// the most years first.
extension TemplateBarView {
    func show(_ lookalike: TemplateBarModel.Lookalike) {
        create.isHidden = true
        let titles = lookalike.renames.map { $0.title(locale: .autoupdatingCurrent) }
        (firstName.title, secondName.title) = (titles[0], titles[1])
        for button in [firstName, secondName, addAnyway] { button.isHidden = false }
    }

    /// Opens Rename in All Years on a folder with the name being replaced, with the other
    /// name typed in.
    func renameLookalike(first: Bool) {
        guard case .lookalike(let lookalike) = shown?.finding, let window else { return }
        let rename = lookalike.renames[first ? 0 : 1]
        Task {
            await RenameInAllYearsSheet.present(
                for: rename.folder, newName: rename.name, browser: browser, on: window,
                undoManager: SharedUndo.manager)
            lookAgain()
        }
    }

    func addLookalikeAnyway() {
        guard case .lookalike(let lookalike) = shown?.finding else { return }
        let bar = FolderTemplatesService.bar(for: browser)
        Task {
            await bar.addAnyway(lookalike)
            lookAgain()
        }
    }
}
