import SwiftUI
import TreewiseCore
import TreewiseUI

/// The bar above a folder's list that offers folders to make, as on the Mac (ADR 0094, ADR
/// 0097, ADR 0102, ADR 0139, ADR 0211): a template's folders or last year's in an empty one,
/// the folders a year lacks, and a question about two nearly equal names. ✕ closes it.
struct TemplateBar: View {
    private static let padding: CGFloat = 12
    private static let spacing: CGFloat = 10
    private static let cornerRadius: CGFloat = 10
    private static let fillOpacity = 0.12

    let browser: BrowserState
    /// The folder shown; `nil` while a search shows other items, or it takes no new ones.
    let folder: FileItem?
    /// What the folder holds.
    let items: [FileItem]
    let undoManager: UndoManager
    /// Opens a sheet of the folder view.
    let ask: (FolderStructureRequest) -> Void
    @Environment(\.locale) private var locale
    @State private var found: TemplateBarModel.Found?

    /// What the bar follows: the folder with what it holds, and folders made anywhere.
    private struct Followed: Hashable {
        let lookedAt: TemplateBarModel.LookedAt
        let changes: Int
        let offersMissing: Bool
    }

    var body: some View {
        // Always there, so that it looks at the folder while it shows nothing.
        VStack(spacing: 0) {
            if let found, found.isAbout(folder) {
                bar(found)
            }
        }
        .task(id: followed) {
            let next = await look()
            if !Task.isCancelled { found = next }
        }
    }

    private var followed: Followed {
        Followed(
            lookedAt: .init(folder: folder, items: items),
            changes: NameServices.templateFoldersChanged.count,
            offersMissing: browser.settings.offersMissingFolders)
    }

    private func look() async -> TemplateBarModel.Found? {
        guard let folder else { return nil }
        return await model.find(in: folder, isEmpty: items.isEmpty)
    }

    private var model: TemplateBarModel { NameServices.templateBar(for: browser) }

    private func bar(_ found: TemplateBarModel.Found) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Self.spacing) {
            // Beside each other where there is room, else the buttons below the line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Self.spacing) {
                    line(found)
                    Spacer()
                    buttons(found.finding)
                }
                VStack(alignment: .leading, spacing: Self.spacing) {
                    line(found)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Self.spacing) { buttons(found.finding) }
                        VStack(alignment: .leading, spacing: Self.spacing) {
                            buttons(found.finding)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            closeMenu(found)
        }
        .padding(Self.padding)
        .background(
            Color.accentColor.opacity(Self.fillOpacity), in: .rect(cornerRadius: Self.cornerRadius)
        )
        .padding(.horizontal)
        .padding(.vertical, Self.padding / 2)
    }

    private func line(_ found: TemplateBarModel.Found) -> some View {
        Text(verbatim: found.finding.text(locale: locale))
            .font(.subheadline)
            // The UI tests find it by it.
            .accessibilityIdentifier("templateBarText")
    }

    @ViewBuilder private func buttons(_ finding: TemplateBarModel.Finding) -> some View {
        Group {
            switch finding {
            case .empty(let offer):
                Button("Create Folders…") { create(offer) }
            case .missing(let offer):
                Button("Create Folders…") { ask(.newFolders(.missing(offer))) }
                addToTemplate(offer)
            case .lookalike(let lookalike):
                ForEach(lookalike.renames, id: \.self) { rename in
                    Button(rename.title(locale: locale)) {
                        ask(.renameInAllYears(rename.folder, to: rename.name))
                    }
                }
                Button("Add Anyway") {
                    Task {
                        await model.addAnyway(lookalike)
                        NameServices.templateFoldersChanged.tell()
                    }
                }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .font(.subheadline)
        .fixedSize(horizontal: true, vertical: false)
    }

    /// Add to Template: to the one template, or, with two the year was made from, to the one
    /// chosen in a menu, the one used last first (ADR 0141).
    @ViewBuilder private func addToTemplate(_ offer: TemplateBarModel.MissingOffer) -> some View {
        if offer.templates.count > 1 {
            Menu("Add to Template") {
                ForEach(offer.templates) { template in
                    Button(template.name) { add(offer, to: template) }
                }
            }
        } else if let template = offer.templates.first {
            Button("Add to Template") { add(offer, to: template) }
        }
    }

    private func closeMenu(_ found: TemplateBarModel.Found) -> some View {
        Menu {
            ForEach(found.closing, id: \.self) { closing in
                Button(closing.title(locale: locale), systemImage: "eye.slash") {
                    self.found = nil
                    Task { await model.close(found, closing) }
                }
            }
        } label: {
            Label("Close", systemImage: "xmark.circle.fill")
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
        }
        // The UI tests find it by it.
        .accessibilityIdentifier("templateBarClose")
    }

    private func create(_ offer: TemplateBarModel.Offer) {
        Task {
            guard let request = await NewFoldersRequest.offered(offer, in: browser) else { return }
            ask(.newFolders(request))
        }
    }

    private func add(_ offer: TemplateBarModel.MissingOffer, to template: FolderTemplate) {
        Task {
            await NameServices.templateList.addMissing(
                offer.missing, from: offer.recognized, year: offer.year, to: template.id,
                undoManager: undoManager)
            await model.remember(made: offer.folder.id, from: template.id, yearBefore: nil)
            NameServices.templateFoldersChanged.tell()
        }
    }
}

extension TemplateBarModel.Found {
    /// Whether it was found in `folder`: another folder's never shows here.
    fileprivate func isAbout(_ folder: FileItem?) -> Bool {
        let about =
            switch finding {
            case .empty(let offer): offer.folder.id
            case .missing(let offer): offer.folder.id
            case .lookalike(let lookalike): lookalike.offer.folder.id
            }
        return about == folder?.id
    }
}
