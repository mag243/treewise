import SwiftUI
import TreewiseCore
import TreewiseUI

/// A name overview being shown, for `fullScreenCover(item:)`.
struct NameReviewShown: Identifiable {
    let id = UUID()
    let model: NameReviewModel
}

/// The name overview on the iPad (ADR 0129), as the Mac's in iPad form: the patterns at the
/// top, the files with their proposals beneath, Cancel and Rename in the bar, and how many
/// are approved with Approve All at the bottom. Where the screen is wide, as an iPad in
/// landscape, the panel about the chosen file shows beside the list, as on the Mac, with Show
/// and Hide Preview; elsewhere a row's ⓘ shows it in a sheet.
struct NameReviewSheet: View {
    let model: NameReviewModel
    let browser: BrowserState
    let settings: BrowserSettings
    let undoManager: UndoManager
    @Environment(\.dismiss) private var dismiss
    @State private var showsPanel = true
    @State private var isShowingDetails = false
    @State private var isEditingSaved = false
    /// The question about the pattern being asked.
    @State private var asked: PatternQuestionAsked?
    /// Whether Rename is at work, so that a second tap does nothing.
    @State private var isKeeping = false
    /// The renaming that stopped halfway, while that is said.
    @State private var stopped: BatchRenameOutcome?
    /// Whether the question was answered, and not cancelled.
    @State private var isAnswered = false

    /// The least width that holds the list and the panel beside it: an iPad in landscape.
    private static let panelMinimumWidth: CGFloat = 1100
    /// The panel's width beside the list.
    private static let panelWidth: CGFloat = 360

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let isWide = geometry.size.width >= Self.panelMinimumWidth
                HStack(spacing: 0) {
                    list(isWide: isWide)
                    if isWide, showsPanel {
                        Divider()
                        NameReviewDetails(model: model).frame(width: Self.panelWidth)
                    }
                }
                .toolbar { toolbar(isWide: isWide) }
            }
            .navigationTitle(Text("Suggest Names: \(model.folder.name)"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $isShowingDetails) {
            NavigationStack {
                NameReviewDetails(model: model)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingDetails = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $isEditingSaved) {
            NavigationStack {
                SavedPatternsList(settings: settings)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isEditingSaved = false }
                        }
                    }
            }
        }
        .sheet(item: $asked, onDismiss: questionClosed) { asked in
            PatternQuestionSheet(question: asked.question) { answer in
                isAnswered = true
                Task {
                    await keep(answer == .elsewhere ? asked.question : nil)
                    isAnswered = false
                    isKeeping = false
                }
            }
        }
        .modifier(NameReviewStoppedAlert(stopped: $stopped) { dismiss() })
        .onDisappear { model.stop() }
    }

    private func list(isWide: Bool) -> some View {
        List {
            if let problem = NameReviewText.text(
                model.startProblem, moduleFailed: model.moduleFailed)
            {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle")
                    Button("Try Again") { Task { await model.retry() } }
                }
            }
            Section {
                NameReviewPatterns(model: model, undoManager: undoManager) { isEditingSaved = true }
            }
            Section {
                ForEach(model.rows) { entry in
                    NameReviewRow(
                        model: model, entry: entry,
                        showDetails: isWide && showsPanel ? nil : { isShowingDetails = true })
                }
            } footer: {
                if !model.hiddenRows.isEmpty { Text(hiddenSummary) }
            }
        }
        .overlay { placeholder }
    }

    @ToolbarContentBuilder private func toolbar(isWide: Bool) -> some ToolbarContent {
        if isWide {
            ToolbarItem(placement: .primaryAction) {
                Button(
                    showsPanel
                        ? String(localized: "Hide Preview") : String(localized: "Show Preview")
                ) { showsPanel.toggle() }
            }
        }
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(renameTitle) { rename() }
                .disabled(isKeeping || !model.canApply && !model.offersKeepingSettings)
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Text("\(approved) of \(model.rows.count) approved")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Approve All") { model.approveAll() }
                .disabled(model.rows.isEmpty)
        }
    }

    @ViewBuilder private var placeholder: some View {
        if model.rows.isEmpty, model.startProblem == nil, !model.moduleFailed {
            if model.session == nil || model.readingCount > 0 {
                // The files are still being read, as from a cloud provider.
                ProgressView { Text("Reading the files…") }
                    .accessibilityIdentifier("reading")
            } else {
                ContentUnavailableView(
                    String(localized: "No files to name"), systemImage: "doc.text")
            }
        }
    }

    private var approved: Int {
        model.rows.filter { $0.state == .approved }.count
    }

    /// With nothing approved the button keeps a changed pattern instead (ADR 0176).
    private var renameTitle: String {
        if model.offersKeepingSettings { return String(localized: "Save Folder Settings") }
        return approved <= 1
            ? String(localized: "Rename") : String(localized: "Rename \(approved) Items")
    }

    /// What lies behind the line: files that already fit, and those always skipped.
    private var hiddenSummary: String {
        let skipped = model.hiddenRows.filter { model.isAlwaysSkipped($0.id) }.count
        let fitting = model.hiddenRows.count - skipped
        return skipped == 0
            ? String(localized: "\(fitting) files already fit")
            : String(localized: "\(fitting) files already fit, \(skipped) always skipped")
    }

    /// Asks first where else a changed pattern is saved (ADR 0198).
    private func rename() {
        isKeeping = true
        Task {
            if let question = await model.patternQuestion() {
                asked = PatternQuestionAsked(question: question)
            } else {
                await keep(nil)
                isKeeping = false
            }
        }
    }

    /// After Cancel, Rename can be pressed again.
    private func questionClosed() {
        if !isAnswered { isKeeping = false }
    }

    /// Renames, or keeps the pattern alone, and saves it to what `question` names too.
    private func keep(_ question: PatternQuestion?) async {
        if model.offersKeepingSettings {
            await model.keepSettings()
            await save(question)
            dismiss()
            return
        }
        await model.apply()
        guard let outcome = model.outcome else { return }
        // Before the renaming registers its Undo, so Undo takes back the names first.
        if !outcome.renamed.isEmpty { await save(question) }
        await browser.finishNameReview(outcome, undoManager: undoManager)
        if outcome.failure == nil { dismiss() } else { stopped = outcome }
    }

    private func save(_ question: PatternQuestion?) async {
        await question?.save(
            templates: NameServices.templateList, settings: NameServices.folderSettings,
            undoManager: undoManager)
    }
}
