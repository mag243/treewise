import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// A folder's pattern is kept when names are renamed with it, or when asked (ADR 0176).
extension NameReviewModelTests {
    private var stored: FolderSettings? {
        get async { await store.settings(forFolderAt: "review") }
    }

    @Test func aPatternTypedAndNotKeptIsGoneAtTheNextReview() async {
        _ = addFile("scan.txt")
        let first = await model(host())
        await first.setTemplate(Self.free, to: "Mine {text}")
        let again = await model(host())
        #expect(again.modules.first?.templateText != "Mine {text}")
        #expect(again.modules.first?.origin != .user)
    }

    @Test func renamingKeepsThePattern() async {
        let item = addFile("scan.txt")
        let model = await model(host())
        await model.setTemplate(Self.free, to: "Mine {text}")
        #expect(model.approve(item.id) == nil)
        await model.apply()
        #expect(await stored?.templates[Self.free] == "Mine {text}")
    }

    @Test func renamingKeepsTheSavedPatternTheFolderFollows() async throws {
        let item = addFile("scan.txt")
        let model = await model(host())
        let doc = try #require(model.savedPatternChoices(for: Self.free).first).pattern
        await model.useSavedPattern(doc.id, for: Self.free)
        #expect(await stored?.savedPatternLinks[Self.free] == nil)
        #expect(model.approve(item.id) == nil)
        await model.apply()
        #expect(await stored?.savedPatternLinks[Self.free]?.id == doc.id)
    }

    /// What is no pattern is saved at once, and leaves the stored pattern alone.
    @Test func anotherChoiceSavedLeavesTheStoredPattern() async {
        let item = addFile("scan.txt")
        let model = await model(host())
        await model.setTemplate(Self.free, to: "Kept {text}")
        await model.keepPattern()
        await model.setTemplate(Self.free, to: "Tried {text}")
        await model.alwaysSkip(item.id)
        #expect(await stored?.alwaysSkipped == ["scan.txt"])
        #expect(await stored?.templates[Self.free] == "Kept {text}")
    }

    @Test func offersKeepingAChangedPatternWhileNothingIsApproved() async {
        let item = addFile("scan.txt")
        let model = await model(host())
        #expect(!model.offersKeepingPattern, "a recognized pattern is not stored")
        await model.setTemplate(Self.free, to: "Mine {text}")
        #expect(model.offersKeepingPattern)
        #expect(model.approve(item.id) == nil)
        #expect(!model.offersKeepingPattern, "Rename keeps it")
    }

    @Test func offersNoKeepingOnceThePatternIsKeptOrTypedBack() async {
        _ = addFile("scan.txt")
        let model = await model(host())
        let before = model.modules.first?.templateText ?? ""
        await model.setTemplate(Self.free, to: "Mine {text}")
        await model.keepPattern()
        #expect(!model.offersKeepingPattern)
        await model.setTemplate(Self.free, to: "Other {text}")
        await model.setTemplate(Self.free, to: "Mine {text}")
        #expect(!model.offersKeepingPattern)
        #expect(before != "Mine {text}")
    }

    /// The list of saved patterns is the app's: Update changes it at once, and a folder
    /// closed without keeping is offered the version it made (ADR 0068).
    @Test func updatingASavedPatternWithoutKeepingOffersItAtTheNextReview() async throws {
        _ = addFile("scan.txt")
        let first = await model(host())
        let doc = try #require(first.savedPatternChoices(for: Self.free).first).pattern
        await first.useSavedPattern(doc.id, for: Self.free)
        await first.keepPattern()
        await first.setTemplate(Self.free, to: "Doc {text} v2")
        await first.updateSavedPattern(for: Self.free)
        let again = await model(host())
        #expect(again.modules.first?.templateText == doc.text)
        #expect(again.newerSavedPattern(for: Self.free)?.text == "Doc {text} v2")
    }

    /// Trying a pattern stores nothing, so a folder never reviewed stays so.
    @Test func tryingAPatternStoresNothing() async throws {
        _ = addFile("scan.txt")
        let model = await model(host())
        #expect(await stored == nil)
        await model.setTemplate(Self.free, to: "Mine {text}")
        await model.useFoundPattern("Found {text}", for: Self.free)
        let doc = try #require(model.savedPatternChoices(for: Self.free).first).pattern
        await model.useSavedPattern(doc.id, for: Self.free)
        await model.resetTemplate(Self.free)
        #expect(await stored == nil)
    }

    /// Another choice saved while an add-on has taken over another's pattern (ADR 0067)
    /// leaves that pattern to be taken over again.
    @Test func anotherChoiceSavedKeepsAPatternTakenOverFromAnotherAddOn() async {
        let item = addFile("scan.txt")
        await store.save(
            FolderSettings(enabledModules: [Self.free], templates: [Self.free: "Mine {text}"]),
            forFolderAt: "review")
        let replacing = ScriptedModuleHost(
            modules: [Self.freeDescription, Self.advancedDescription],
            answers: ["advanced": .success([["text": .text("New")]])])
        let first = await model(replacing)
        await first.alwaysSkip(item.id)
        let again = await model(replacing)
        #expect(again.modules.first?.templateText == "Mine {text}")
        #expect(again.modules.first?.isOn == true)
    }
}
