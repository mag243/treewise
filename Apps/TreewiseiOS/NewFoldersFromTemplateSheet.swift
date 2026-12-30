import SwiftUI
import TreewiseCore
import TreewiseUI

/// New Folders from Template and Paste Structure… (ADR 0091, ADR 0095 to ADR 0097, ADR 0099)
/// over the Mac's model: the fields the tree holds, with what Treewise proposes, and the
/// folders they make, each new, already there or left out. A template rooted at `{year}`
/// chosen on a year's folder fills that folder itself, and the folder made remembers its
/// template (ADR 0141); a structure pasted is made inside, from no template.
struct NewFoldersFromTemplateSheet: View {
    let request: NewFoldersRequest
    let browser: BrowserState
    let undoManager: UndoManager
    @State private var model: FolderTemplateSheetModel?
    /// Whether the folder's new, empty folders are offered this template (ADR 0097).
    @State private var offersInFolder = false
    /// The existing folders that fit the template too, once they are read (ADR 0199).
    @State private var beside: FoldersThatFit?
    /// The folders a file's name left out, said once the others are made.
    @State private var leftOut: [[String]] = []
    @State private var isCreating = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    NewFoldersForm(
                        model: model, beside: beside, offeringFolder: offeringFolder,
                        offersInFolder: $offersInFolder)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(Text(sizeClass == .compact ? request.shortTitle : request.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create Folders") { Task { await create() } }
                        .disabled(model?.canCreate != true || isCreating)
                }
            }
            .alert(
                String(localized: "Some folders were left out"),
                isPresented: Binding(get: { !leftOut.isEmpty }, set: { _ in dismiss() })
            ) {
                Button("OK", role: .cancel) { dismiss() }
            } message: {
                let names = leftOut.map { "“\($0.joined(separator: "/"))”" }
                Text("A file has the name of \(names.formatted(.list(type: .and))).")
            }
        }
        .sheetFitsContent()
        .task { await start() }
    }

    private func start() async {
        let place = await place()
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let started = FolderTemplateSheetModel(
            template: request.tree, place: place, fileSystem: browser.fileSystem,
            currentYear: parts.year ?? 0,
            today: FolderTemplateValues.Day(
                year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1))
        await started.start()
        model = started
        beside = await foldersThatFit(place)
    }

    /// The folders beside the one made that fit the template and follow none; nil for a
    /// structure that is no saved template.
    private func foldersThatFit(_ place: FolderTemplateSheetModel.Place) async -> FoldersThatFit? {
        guard let template = request.template else { return nil }
        let (parent, filled): (FileItem.ID?, FileItem.ID?) =
            switch place {
            case .inside(let folder): (folder, nil)
            case .filling(let folder): (folder.parentID, folder.id)
            }
        guard let parent else { return nil }
        return await FoldersThatFit.find(
            in: parent, fitting: template, without: filled,
            links: NameServices.links(for: browser))
    }

    /// Where the folders go: a template rooted at `{year}` chosen on a year's folder fills it.
    private func place() async -> FolderTemplateSheetModel.Place {
        switch request.place {
        case .filling(let folder): return .filling(folder)
        case .chosen(let folder):
            let item = try? await browser.fileSystem.item(at: folder)
            if let item, request.template?.yearOfFolderItFills(named: item.name) != nil {
                return .filling(item)
            }
            return .inside(folder)
        }
    }

    /// The folder whose new folders can be offered this template: the one a saved template's
    /// folders are made in.
    private var offeringFolder: FileItem.ID? {
        guard request.template != nil, case .inside(let folder) = model?.place else { return nil }
        return folder
    }

    private func create() async {
        guard !isCreating, let model, let tree = model.tree else { return }
        isCreating = true
        defer { isCreating = false }
        // Why it failed, or ended partway, the folder says once the sheet is gone.
        guard
            let outcome = await browser.createFolders(
                making: tree, at: model.place, undoManager: undoManager)
        else { return dismiss() }
        await NameServices.giveNames(of: tree, to: outcome.made)
        let bar = NameServices.templateBar(for: browser)
        await bar.remember(
            made: model.place.root(of: tree), from: request.template?.id,
            yearBefore: request.yearBefore)
        await NameServices.folderSettings.dropCopies(of: NameServices.templateList.templates)
        if let beside, let template = request.template {
            await beside.follow(
                template, settings: NameServices.folderSettings, undoManager: undoManager)
        }
        if offersInFolder, let offeringFolder, let template = request.template {
            await bar.offer(template.id, in: offeringFolder)
        }
        NameServices.templateFoldersChanged.tell()
        if outcome.leftOut.isEmpty {
            dismiss()
        } else {
            leftOut = outcome.leftOut
        }
    }
}

/// The sheet's fields and the folders they make, following the model.
private struct NewFoldersForm: View {
    let model: FolderTemplateSheetModel
    /// The existing folders that fit the template too.
    let beside: FoldersThatFit?
    /// The folder whose new folders can be offered the template, if any.
    let offeringFolder: FileItem.ID?
    @Binding var offersInFolder: Bool

    /// The years a year's field steps through.
    private static let years = 1900...2099
    /// The highest number the number's field steps to.
    private static let mostNumber = 999_999
    /// How far a folder is set in for each level below the root.
    private static let indent: CGFloat = 20

    var body: some View {
        Form {
            if !model.fields.isEmpty {
                Section {
                    ForEach(model.fields, id: \.self, content: field)
                }
            }
            Section {
                ForEach(model.entries, id: \.path, content: entry)
            } footer: {
                summary
            }
            if let beside {
                FoldersThatFitRows(
                    folders: beside,
                    title: String(localized: "Let these existing folders follow it too:"))
            }
            if let offeringFolder {
                Section {
                    Toggle(
                        "Offer for new folders in \(TemplateBarModel.name(of: offeringFolder))",
                        isOn: $offersInFolder)
                }
            }
        }
        .reportsSheetHeight()
    }

    @ViewBuilder
    private func field(_ field: FolderTemplateField) -> some View {
        switch field {
        case .year:
            let year = model.values.year ?? Self.years.lowerBound
            Stepper(value: binding(year) { await model.setYear($0) }, in: Self.years) {
                LabeledContent(String(localized: "Year"), value: String(year))
            }
        case .number:
            let number = model.values.number?.value ?? 0
            Stepper(value: binding(number) { await model.setNumber($0) }, in: 0...Self.mostNumber) {
                LabeledContent(String(localized: "Number"), value: String(number))
            }
        case .text:
            TextField(
                String(localized: "Text"),
                text: binding(model.values.text ?? "") { await model.setText($0) },
                prompt: Text("Required")
            )
            .accessibilityIdentifier("templateText")
        case .date:
            DatePicker(
                String(localized: "Date"), selection: dateBinding, displayedComponents: .date)
        }
    }

    private func entry(_ entry: FolderTemplatePlan.Entry) -> some View {
        HStack {
            Label(entry.path.last ?? "", systemImage: "folder")
                .strikethrough(entry.state == .leftOut)
            Spacer()
            switch entry.state {
            case .new: EmptyView()
            case .existing: Text("already there").foregroundStyle(.tertiary)
            case .leftOut: Text("a file has this name · left out").foregroundStyle(.orange)
            }
        }
        .padding(.leading, CGFloat(max(entry.path.count - 1, 0)) * Self.indent)
    }

    @ViewBuilder private var summary: some View {
        if let problem = model.problem {
            Text(TemplateProblemText.text(for: problem)).foregroundStyle(.orange)
        } else if model.toMakeCount == 0 {
            Text("Every folder is already there.")
        } else {
            Text("Creates \(model.toMakeCount) folders.")
        }
    }

    private func binding<Value>(
        _ value: Value, set: @escaping @MainActor (Value) async -> Void
    ) -> Binding<Value> {
        Binding(get: { value }, set: { new in Task { await set(new) } })
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: {
                guard let day = model.values.date else { return .now }
                let parts = DateComponents(year: day.year, month: day.month, day: day.day)
                return Calendar.current.date(from: parts) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
                let day = FolderTemplateValues.Day(
                    year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1)
                Task { await model.setDate(day) }
            })
    }
}
