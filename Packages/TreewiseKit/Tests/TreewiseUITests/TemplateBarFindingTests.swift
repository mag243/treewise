import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// What the bar above a folder's list shows, in words, and what closing it offers, for both
/// apps (ADR 0094, 0102, 0139, 0211).
@MainActor
@Suite struct TemplateBarFindingTests {
    private static let english = Locale(identifier: "en")
    private static let year = FolderTemplate(
        id: "year", name: "Household Year", root: FolderTree(name: "{year}"))

    let fileSystem = ChangingFileSystem()
    let settings = MemoryFolderSettings()

    private func model(_ templates: [FolderTemplate] = []) -> TemplateBarModel {
        let fileSystem = fileSystem
        return TemplateBarModel(
            fileSystem: fileSystem, settings: settings,
            templates: MemoryFolderTemplates(templates),
            yearBefore: { id in
                guard let folder = try? await fileSystem.item(at: id),
                    let tree = try? await fileSystem.folderTree(of: folder)
                else { return nil }
                return FolderTree(name: FolderTree.yearField, folders: tree.folders)
            })
    }

    /// `Admin` with a folder for each of `years`, holding its folders.
    private func admin(_ years: [(String, [String])]) async throws -> [FileItem] {
        let admin = try await fileSystem.addFolder("Admin", in: "documents")
        var made: [FileItem] = []
        for (year, folders) in years {
            let folder = try await fileSystem.addFolder(year, in: admin.id)
            for name in folders { try await fileSystem.addFolder(name, in: folder.id) }
            made.append(folder)
        }
        return made
    }

    @Test func anEmptyYearIsOfferedTheYearBefore() async throws {
        let years = try await admin([("2026", ["Tax"]), ("2027", [])])
        let found = try #require(await model().find(in: years[1], isEmpty: true))
        #expect(
            found.finding.text(locale: Self.english)
                == "2027 is empty. Create the folders of 2026 here?")
        #expect(
            found.closing.map { $0.title(locale: Self.english) }
                == ["Don’t Show for This Folder", "Don’t Show in Admin"])
    }

    @Test func aFolderAtALocationsTopHasNoFolderAboveToCloseTheBarIn() async throws {
        let folder = try await fileSystem.addFolder("2027", in: "documents")
        let top = FileItem(
            id: folder.id, name: folder.name, kind: .folder, parentID: "outside",
            volume: folder.volume)
        let found = try #require(await model([Self.year]).find(in: top, isEmpty: true))
        #expect(
            found.finding.text(locale: Self.english)
                == "2027 is empty. Create the folders of Household Year here?")
        #expect(found.closing == [.forThisFolder])
    }

    @Test func aYearThatLacksFoldersSaysHowMany() async throws {
        let years = try await admin([("2026", ["Tax", "Bank", "Car"]), ("2027", ["Bank"])])
        let found = try #require(await model().find(in: years[1], isEmpty: false))
        #expect(found.finding.text(locale: Self.english) == "2027 lacks 2 folders of 2026.")
        #expect(
            found.closing.map { $0.title(locale: Self.english) }
                == ["Don’t Show These Folders", "Don’t Show for This Folder"])
    }

    @Test(.tags(.localization), .needsCompiledStrings)
    func aYearThatLacksOneFolderSaysSoInTheSingular() async throws {
        let years = try await admin([("2026", ["Tax", "Bank"]), ("2027", ["Bank"])])
        let found = try #require(await model().find(in: years[1], isEmpty: false))
        #expect(found.finding.text(locale: Self.english) == "2027 lacks 1 folder of 2026.")
    }

    @Test func aNearlyEqualNameIsAskedAboutWithTheCommonNameFirst() async throws {
        let years = try await admin([
            ("2023", ["Insurance", "Bank"]), ("2024", ["Insurance", "Bank"]),
            ("2025", ["Insurance", "Bank"]), ("2026", ["Insurance", "Bank"]),
            ("2027", ["Insurence", "Bank"]),
        ])
        let found = try #require(await model().find(in: years[4], isEmpty: false))
        guard case .lookalike(let lookalike) = found.finding else {
            Issue.record("no question")
            return
        }
        #expect(
            found.finding.text(locale: Self.english)
                == "“Insurance” in 2023–2026 looks like “Insurence” in 2027.")
        #expect(
            lookalike.renames.map { $0.title(locale: Self.english) }
                == ["Rename in 2027 to “Insurance”", "Rename in 4 Years to “Insurence”"])
        #expect(lookalike.renames[0].folder == lookalike.presentFolder)
        #expect(lookalike.renames[0].name == "Insurance")
    }

    @Test func eachWayToCloseTheBarKeepsItClosed() async throws {
        let years = try await admin([
            ("2026", ["Tax", "Bank"]), ("2027", []), ("2028", ["Bank"]),
        ])
        try await fileSystem.addFolder("Bank", in: years[1].id)
        let model = model()
        let missing = try #require(await model.find(in: years[1], isEmpty: false))
        await model.close(missing, .theseFolders)
        #expect(await model.find(in: years[1], isEmpty: false) == nil)

        let empty = try await fileSystem.addFolder("2029", in: "documents/Admin")
        let offer = try #require(await model.find(in: empty, isEmpty: true))
        let above = try #require(offer.closing.last)
        await model.close(offer, above)
        #expect(await model.find(in: empty, isEmpty: true) == nil)
    }

    @Test func itLooksAgainAsWhatAYearHoldsChangesAndElsewhereOnlyAsItFillsOrEmpties() async throws
    {
        let years = try await admin([("2027", ["Bank"])])
        let bank = try await fileSystem.item(at: "documents/Admin/2027/Bank")
        #expect(
            TemplateBarModel.LookedAt(folder: years[0], items: [])
                != .init(folder: years[0], items: [bank]))
        let other = try await fileSystem.addFolder("Tax", in: years[0].id)
        #expect(
            TemplateBarModel.LookedAt(folder: years[0], items: [bank])
                != .init(folder: years[0], items: [bank, other]))
        #expect(
            TemplateBarModel.LookedAt(folder: bank, items: [years[0]])
                == .init(folder: bank, items: [years[0], other]))
    }
}
