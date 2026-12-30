import SwiftUI
import TreewiseCore
import TreewiseUI
import UniformTypeIdentifiers

/// One template in Settings' Templates tab (ADR 0143): its name, and its tree with each
/// folder at its depth and its name pattern below it. A tap changes both (ADR 0211); its swipe and menu make a
/// folder inside, move it into another, take its name settings off (ADR 0101) and delete it.
/// Every change is saved at once, with Undo; ⋯ exports the template.
struct TemplateEditor: View {
    let model: FolderTemplatesModel
    let settings: BrowserSettings
    let id: String
    let undoManager: UndoManager
    /// Why the name typed was not taken as the user went back, which the list says.
    @Binding var refusedOnLeaving: String?
    /// Why a change was not taken, while it is shown.
    @State private var problem: String?
    @State private var name = ""
    @State private var editing: TemplateTreeRows.Row?
    @State private var isExporting = false

    /// How far a folder is set in for each level below the root.
    private static let indent: CGFloat = 20

    private var template: FolderTemplate? { model.templates.first { $0.id == id } }

    var body: some View {
        List {
            Section {
                TextField(String(localized: "Name"), text: $name)
                    .onSubmit { renameTemplate { problem = $0 } }
                    .accessibilityIdentifier("templateName")
            }
            if let template {
                Section {
                    ForEach(TemplateTreeRows.rows(of: template.root), id: \.path) { row in
                        folder(row, in: template.root)
                    }
                } footer: {
                    Text(
                        "Tap a folder to change its name or name pattern. Its menu creates a folder inside, moves or deletes it."
                    )
                }
            }
        }
        .navigationTitle(Text(template?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Export…", systemImage: "square.and.arrow.up") { isExporting = true }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $editing) { row in
            TemplateFolderSheet(
                row: row, model: model, settings: settings, id: id, undoManager: undoManager)
        }
        .fileExporter(
            isPresented: $isExporting, document: template.flatMap(TemplateDocument.init),
            contentType: .json,
            defaultFilename: String(localized: "\(template?.name ?? "") Folder Template")
        ) { _ in }
        .onAppear { name = template?.name ?? "" }
        .onDisappear { renameTemplate { refusedOnLeaving = $0 } }
        .modifier(TemplateProblemAlert(problem: $problem))
    }

    private func folder(_ row: TemplateTreeRows.Row, in root: FolderTree) -> some View {
        Button {
            editing = row
        } label: {
            HStack {
                // A symbol and a text rather than a Label, whose symbol a list sets in a
                // column of its own, apart from the row's indent.
                Image(systemName: "folder").foregroundStyle(Color.accentColor)
                VStack(alignment: .leading) {
                    Text(row.tree.name).foregroundStyle(Color.primary)
                    if let pattern = row.tree.names?.pattern {
                        Text(NameMarkColors.text(pattern, marks: NameMark.inPattern(pattern)))
                            .font(.caption.monospaced())
                            .foregroundStyle(Color.primary)
                    }
                }
            }
            .padding(.leading, CGFloat(row.depth) * Self.indent)
        }
        .contextMenu { menu(for: row, in: root) }
        .swipeActions {
            if !row.path.isEmpty {
                Button("Delete", role: .destructive) { remove(row) }
            }
            Button("New Folder Inside") { add(in: row) }
        }
    }

    @ViewBuilder
    private func menu(for row: TemplateTreeRows.Row, in root: FolderTree) -> some View {
        Button("New Folder Inside", systemImage: "folder.badge.plus") { add(in: row) }
        Button("Rename", systemImage: "pencil") { editing = row }
        if !row.path.isEmpty {
            let targets = Self.targets(for: row, in: root)
            if !targets.isEmpty {
                Menu("Move Into", systemImage: "folder") {
                    ForEach(targets, id: \.path) { target in
                        Button(
                            target.path.isEmpty ? root.name : target.path.joined(separator: " › ")
                        ) {
                            move(row, into: target)
                        }
                    }
                }
            }
        }
        if row.tree.names != nil {
            Button("Remove Name Settings", systemImage: "textformat") {
                change { await model.removeNames(at: row.path, of: id, undoManager: undoManager) }
            }
        }
        if !row.path.isEmpty {
            Button("Delete", systemImage: "trash", role: .destructive) { remove(row) }
        }
    }

    /// The folders `row` can move into: not itself, nothing inside it, nor where it is.
    private static func targets(for row: TemplateTreeRows.Row, in root: FolderTree)
        -> [TemplateTreeRows.Row]
    {
        TemplateTreeRows.rows(of: root).filter { target in
            !target.path.starts(with: row.path) && target.path != Array(row.path.dropLast())
        }
    }

    /// Gives the template the name typed, or takes that back and tells `refused` why not.
    private func renameTemplate(_ refused: @escaping (String) -> Void) {
        guard let template, name != template.name else { return }
        let newName = name
        Task {
            await model.rename(id, to: newName, undoManager: undoManager)
            guard let problem = model.problem else { return }
            name = template.name
            refused(TemplateProblemText.text(for: problem))
        }
    }

    /// Makes a change, and says why when the template does not take it.
    private func change(_ change: @escaping () async -> Void) {
        Task {
            await change()
            problem = model.problem.map(TemplateProblemText.text(for:))
        }
    }

    private func add(in row: TemplateTreeRows.Row) {
        let name = String(localized: "untitled folder")
        change {
            await model.addFolder(in: row.path, of: id, named: name, undoManager: undoManager)
        }
    }

    private func remove(_ row: TemplateTreeRows.Row) {
        change { await model.removeFolder(row.path, of: id, undoManager: undoManager) }
    }

    private func move(_ row: TemplateTreeRows.Row, into target: TemplateTreeRows.Row) {
        change {
            await model.moveFolder(row.path, into: target.path, of: id, undoManager: undoManager)
        }
    }
}

extension TemplateTreeRows.Row: Identifiable {
    var id: [String] { path }
}

/// A template's file for Export… (ADR 0141): JSON with its id.
struct TemplateDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init?(_ template: FolderTemplate) {
        guard let data = try? FolderTemplateFile.data(of: template) else { return nil }
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
