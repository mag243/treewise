import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// What Commands ▸ offers for what was clicked, filled in where it runs (ADR 0155).
@MainActor
@Suite struct BrowserStateCommandsTests {
    private let day = FolderTemplateValues.Day(year: 2026, month: 11, day: 29)
    private let reader = ScriptedGitReader()

    private func browser(
        at folder: FileItem.ID = "documents", inRepository: Bool = false,
        repository: FileItem.ID? = nil, commands: [(String, String)], scope: CommandScope? = nil
    ) async -> BrowserState {
        let settings = BrowserSettings(store: MemorySettingsStore())
        for (name, command) in commands {
            _ = settings.customCommands.add(name: name, command: command)
        }
        if let scope, let first = settings.customCommands.commands.first {
            settings.customCommands.change(first.id, scope: scope)
        }
        if inRepository { _ = reader.addRepository(at: folder, porcelain: "# branch.head main") }
        if let repository {
            _ = reader.addRepository(at: repository, porcelain: "# branch.head main")
        }
        let browser = BrowserState(
            fileSystem: Fixture.standard, watcher: ManualFolderWatcher(), startFolder: folder,
            settings: settings, gitStatus: GitStatusModel(reader: reader, pause: .zero))
        await browser.start()
        return browser
    }

    private func items(_ ids: FileItem.ID...) async throws -> [FileItem] {
        var items: [FileItem] = []
        for id in ids { items.append(try await Fixture.standard.item(at: id)) }
        return items
    }

    private func settles(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<1_000 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }

    @Test func offersTheCommandsInTheirOrderWithTheDefaultMarked() async {
        let browser = await browser(commands: [("Claude Code", "claude"), ("Lazygit", "lazygit")])
        let offered = browser.offeredCommands(for: [], on: day)
        #expect(offered.map(\.command.name) == ["Claude Code", "Lazygit"])
        #expect(offered.map(\.isDefault) == [true, false])
    }

    @Test func runsInTheFolderOpenInTerminalWouldOpen() async throws {
        let browser = await browser(at: "home", commands: [("Claude", "claude {folder}")])
        let offered = browser.offeredCommands(for: try await items("projects"), on: day)
        #expect(offered.first?.folder == "projects")
        #expect(offered.first?.line == "claude projects")
    }

    @Test func aCommandOnTheSelectionRunsInTheFolderShown() async throws {
        let browser = await browser(commands: [("Zip", "zip {folder}.zip {selection}")])
        let offered = browser.offeredCommands(for: try await items("invoices", "doc2"), on: day)
        #expect(offered.first?.folder == "documents")
        // The fixture's ids stand for paths, so `doc2` is the name on disk.
        #expect(offered.first?.line == "zip documents.zip invoices doc2")
    }

    @Test func aCommandOnTheSelectionIsLeftOutWithNothingSelected() async {
        let browser = await browser(commands: [("Zip", "zip x.zip {selection}")])
        #expect(browser.offeredCommands(for: [], on: day).isEmpty)
    }

    @Test func aCommandOnTheRepositoryIsLeftOutOutsideOne() async {
        let browser = await browser(commands: [("Claude", "cd {repo:path} && claude")])
        #expect(browser.offeredCommands(for: [], on: day).isEmpty)
    }

    @Test func aCommandOnTheRepositoryIsFilledInInsideOne() async {
        let browser = await browser(
            inRepository: true, commands: [("Claude", "cd {repo:path} && claude")])
        defer { browser.stop() }
        #expect(await settles { !browser.offeredCommands(for: [], on: day).isEmpty })
        #expect(browser.offeredCommands(for: [], on: day).first?.line == "cd documents && claude")
    }

    @Test func aCommandOnTheRepositoryTakesTheRepositoryOfTheFolderItRunsIn() async throws {
        let browser = await browser(
            at: "home", repository: "projects", commands: [("Claude", "cd {repo:path} && claude")])
        defer { browser.stop() }
        #expect(browser.offeredCommands(for: [], on: day).isEmpty, "home is in none")
        let offered = browser.offeredCommands(for: try await items("projects"), on: day)
        #expect(offered.first?.line == "cd projects && claude")
    }

    @Test func aCommandOnTheSelectionIsLeftOutInThisMac() async throws {
        let browser = await browser(at: .computer, commands: [("Sizes", "du -sh {selection}")])
        #expect(browser.offeredCommands(for: try await items("usb"), on: day).isEmpty)
    }

    @Test func aCommandIsLeftOutWhereItsScopeDoesNotApply() async throws {
        let files = CommandScope(folders: false, folderNames: "*", files: true, fileNames: "*.md")
        let browser = await browser(commands: [("Sums", "shasum {selection}")], scope: files)
        #expect(!browser.offeredCommands(for: try await items("doc2"), on: day).isEmpty)
        #expect(browser.offeredCommands(for: try await items("doc1"), on: day).isEmpty)
        #expect(browser.offeredCommands(for: try await items("invoices"), on: day).isEmpty)
    }

    @Test func withNothingSelectedTheFolderShownCountsForTheScope() async {
        let folders = CommandScope(
            folders: true, folderNames: "documents", files: false, fileNames: "*")
        let browser = await browser(commands: [("Here", "ls")], scope: folders)
        #expect(!browser.offeredCommands(for: [], on: day).isEmpty)
    }

    @Test func aCommandWhoseProgramIsMissingIsLeftOut() async {
        let browser = await browser(commands: [("Claude", "claude"), ("Lazygit", "lazygit")])
        let offered = browser.offeredCommands(for: [], missing: ["lazygit"], on: day)
        #expect(offered.map(\.command.name) == ["Claude"])
    }

    @Test func aCommandWithAProblemIsLeftOut() async {
        let browser = await browser(commands: [("Broken", "echo {name}")])
        #expect(browser.offeredCommands(for: [], on: day).isEmpty)
    }

    @Test func nothingIsOfferedInThisMac() async {
        let browser = await browser(at: .computer, commands: [("Claude", "claude")])
        #expect(browser.offeredCommands(for: [], on: day).isEmpty)
    }
}
