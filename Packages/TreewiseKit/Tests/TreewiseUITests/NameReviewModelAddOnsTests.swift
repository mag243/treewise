import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// What Settings decides for the add-ons, in the overview (ADR 0070).
extension NameReviewModelTests {
    private var catalog: [String] { [Self.free, Self.paid] }

    @Test func leavesOutAnAddOnTurnedOffInSettings() async {
        _ = addFile("scan.pdf")
        var addOns = AddOnPreferences()
        addOns.setOn(Self.paid, on: false, catalog: catalog)
        let model = await model(
            host(modules: [Self.freeDescription, Self.paidDescription]), addOns: addOns)
        #expect(model.modules.map(\.id) == [Self.free])
    }

    @Test func aNewFolderStartsWithTheAddOnsOnInNewFolders() async {
        _ = addFile("scan.pdf")
        var addOns = AddOnPreferences()
        addOns.setOnInNewFolders(Self.paid, on: true, catalog: catalog, defaultID: Self.free)
        addOns.move(Self.paid, to: 0, catalog: catalog)
        let model = await model(
            host(modules: [Self.freeDescription, Self.paidDescription]), addOns: addOns)
        #expect(model.modules.map(\.id) == [Self.paid, Self.free])
        #expect(model.modules.map(\.isOn) == [true, true])
    }

    @Test func aFolderWithoutItsOwnOrderTakesTheDefaultOrder() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.free], templates: [:]), forFolderAt: "review")
        var addOns = AddOnPreferences()
        addOns.move(Self.paid, to: 0, catalog: catalog)
        let model = await model(
            host(modules: [Self.freeDescription, Self.paidDescription]), addOns: addOns)
        #expect(model.modules.map(\.id) == [Self.paid, Self.free])
    }

    @Test func aFolderWhoseAddOnsAreAllTurnedOffTakesTheNewFolderOnes() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.paid], templates: [:]), forFolderAt: "review")
        var addOns = AddOnPreferences()
        addOns.setOn(Self.paid, on: false, catalog: catalog)
        let model = await model(
            host(modules: [Self.freeDescription, Self.paidDescription]), addOns: addOns)
        #expect(model.modules.map(\.id) == [Self.free])
        #expect(model.modules.first?.isOn == true)
    }
}

/// A module that replaces the free one, as the advanced file name patterns module does (ADR 0067).
extension NameReviewModelTests {
    static let advancedDescription = AddOnDescription(
        id: "advanced", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "date", kind: .date), .init(name: "text", kind: .text)],
        defaultTemplate: "Adv {text}", name: "Advanced", replaces: [free])

    private func replacingHost() -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.freeDescription, Self.advancedDescription],
            answers: ["advanced": .success([["text": .text("New")]])])
        host.setDerivedTemplate("Doc {text}", for: "advanced")
        return host
    }

    @Test func offersTheReplacingModuleInsteadOfTheFreeOne() async {
        _ = addFile("scan.txt")
        let model = await model(replacingHost())
        #expect(model.modules.map(\.id) == ["advanced"])
        #expect(model.modules.first?.isOn == true, "it is on in a new folder, as the free one was")
    }

    @Test func theReplacingModuleTakesTheFoldersSettingsForTheFreeOne() async {
        let item = addFile("scan.txt")
        await store.save(
            FolderSettings(enabledModules: [Self.free], templates: [Self.free: "Mine {text}"]),
            forFolderAt: "review")
        let model = await model(replacingHost())
        #expect(model.modules.first?.isOn == true)
        #expect(model.modules.first?.templateText == "Mine {text}")
        #expect(model.session?.entry(item.id)?.currentName == "Mine New.txt")
    }

    @Test func theReplacingModuleTakesTheChoicesInSettingsForTheFreeOne() async {
        _ = addFile("scan.txt")
        var addOns = AddOnPreferences()
        addOns.setOnInNewFolders(
            Self.paid, on: true, catalog: [Self.free, Self.paid], defaultID: Self.free)
        addOns.move(Self.paid, to: 0, catalog: [Self.free, Self.paid])
        let model = await model(
            ScriptedModuleHost(
                modules: [Self.freeDescription, Self.paidDescription, Self.advancedDescription],
                answers: [:]), addOns: addOns)
        #expect(model.modules.map(\.id) == [Self.paid, "advanced"])
    }
}

/// The licence goes with every question to a module (ADR 0071).
extension NameReviewModelTests {
    @Test func asksAModuleWithTheLicenceKeysAndTheTrialsDates() async {
        _ = addFile("scan.txt")
        let licence = LicenceContext(
            keys: ["TW1-x"], trialStarts: [Self.paid: Date()], lastSeen: Date())
        let host = host()
        _ = await model(host, licence: licence)
        #expect(host.requests.last?.licence == licence)
    }
}

/// What was chosen for an add-on that may not work stays chosen (ADR 0070, ADR 0071).
extension NameReviewModelTests {
    @Test func keepsTheFoldersChoiceForAnAddOnTurnedOffInSettings() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.free, Self.paid], templates: [:]),
            forFolderAt: "review")
        var addOns = AddOnPreferences()
        addOns.setOn(Self.paid, on: false, catalog: [Self.free, Self.paid])
        let model = await model(
            host(modules: [Self.freeDescription, Self.paidDescription]), addOns: addOns)
        await model.moveModule(Self.free, to: 0)
        #expect(
            await store.settings(forFolderAt: "review")?.enabledModules.contains(Self.paid) == true)
    }
}

/// An add-on without a licence (ADR 0071).
extension NameReviewModelTests {
    private func unlicensedHost(_ modules: [AddOnDescription]) -> ScriptedModuleHost {
        let host = host(
            modules: modules,
            answers: [
                Self.free: .success([["text": .text("New")]]),
                Self.paid: .success([["company": .text("Co")]]),
            ])
        host.setLicenceState(.unlicensed, for: Self.paid)
        return host
    }

    @Test func offersNoAddOnWhoseLicenceCouldNotBeChecked() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.free, Self.paid], templates: [:]),
            forFolderAt: "review")
        let host = host(
            modules: [Self.freeDescription, Self.paidDescription],
            answers: [
                Self.free: .success([["text": .text("New")]]),
                Self.paid: .success([["company": .text("Co")]]),
            ])
        host.failLicenceChecks(of: Self.paid)
        let model = await model(host)
        #expect(model.modules.first { $0.id == Self.paid }?.isOn != true)
    }

    @Test func showsAnAddOnWithoutALicenceAsOffAndAsksItNothing() async {
        _ = addFile("scan.pdf")
        await store.save(
            FolderSettings(enabledModules: [Self.free, Self.paid], templates: [:]),
            forFolderAt: "review")
        let host = unlicensedHost([Self.freeDescription, Self.paidDescription])
        let model = await model(host)
        let paid = model.modules.first { $0.id == Self.paid }
        #expect(paid?.isOn == false)
        #expect(paid?.licence == .unlicensed)
        #expect(model.modules.first { $0.id == Self.free }?.isOn == true)
        await model.setModule(Self.paid, on: true)
        #expect(model.modules.first { $0.id == Self.paid }?.isOn == false, "it cannot be turned on")
        #expect(
            await store.settings(forFolderAt: "review")?.enabledModules.contains(Self.paid) == true)
    }

    /// A trial starts only when the user asks (ADR 0088): until then the add-on is off and
    /// cannot be turned on, and the one it replaces keeps working.
    @Test func anAddOnNotTriedIsOffAndGivesTheFreeOneBack() async {
        _ = addFile("scan.txt")
        let host = host(
            modules: [Self.freeDescription, Self.advancedDescription],
            answers: [Self.free: .success([["text": .text("New")]])])
        host.setLicenceState(.notTried, for: "advanced")
        let model = await model(host)
        #expect(model.modules.first { $0.id == Self.free }?.isOn == true)
        let advanced = model.modules.first { $0.id == "advanced" }
        #expect(advanced?.licence == .notTried)
        #expect(advanced?.isOn != true)
        await model.setModule("advanced", on: true)
        #expect(model.modules.first { $0.id == "advanced" }?.isOn != true, "it cannot be turned on")
    }

    @Test func aReplacingAddOnWithoutALicenceGivesTheFreeOneBack() async {
        _ = addFile("scan.txt")
        let host = host(
            modules: [Self.freeDescription, Self.advancedDescription],
            answers: [Self.free: .success([["text": .text("New")]])])
        host.setLicenceState(.unlicensed, for: "advanced")
        let model = await model(host)
        #expect(model.modules.first { $0.id == Self.free }?.isOn == true)
        #expect(model.modules.first { $0.id == "advanced" }?.licence == .unlicensed)
    }
}

/// More than one pattern to pick from (ADR 0067).
extension NameReviewModelTests {
    @Test func offersTheTemplatesAModuleRecognizedWithHowManyNamesFitEach() async {
        _ = addFile("Doc One.txt")
        _ = addFile("Doc Two.txt")
        _ = addFile("Scan 3.txt")
        let host = host()
        host.setDerivedTemplates(["Doc {text}", "Scan {seq}"], for: Self.free)
        let model = await model(host)
        let candidates = model.modules.first?.candidates ?? []
        #expect(candidates.map(\.text) == ["Doc {text}", "Scan {seq}"])
        #expect(candidates.map(\.fits) == [2, 1])
        #expect(candidates.first?.of == 3)
    }
}

/// Only files count when a module recognizes a folder's pattern (ADR 0067).
extension NameReviewModelTests {
    @Test func asksTheModuleAboutTheFilesNotTheSubfolders() async {
        _ = addFile("Doc One.txt")
        fileSystem.add(
            FileItem(
                id: "review/Sub", name: "Sub", kind: .folder, parentID: folder.id,
                volume: folder.volume))
        let host = host()
        _ = await model(host)
        #expect(host.namesAskedAbout.last == ["Doc One.txt"])
    }

    @Test func saysHowManyFilesFitAPatternThatFewerThanFourFifthsFit() async {
        for name in ["Scan 1.txt", "Scan 2.txt", "Scan 3.txt", "Other.txt"] { _ = addFile(name) }
        let host = host()
        host.setDerivedTemplate("Scan {seq}", for: Self.free)
        let model = await model(host)
        let module = model.modules.first
        let fit = module?.recognizedFit
        #expect(fit?.text == "Scan {seq}")
        #expect(fit?.fits == 3)
        #expect(fit?.of == 4)
        #expect(module?.isClearlyRecognized == false)
    }

    @Test func aPatternEveryFileFitsIsClearlyRecognized() async {
        for name in ["Scan 1.txt", "Scan 2.txt", "Scan 3.txt"] { _ = addFile(name) }
        let host = host()
        host.setDerivedTemplate("Scan {seq}", for: Self.free)
        let model = await model(host)
        #expect(model.modules.first?.recognizedFit?.fits == 3)
        #expect(model.modules.first?.isClearlyRecognized == true)
    }
}

/// An add-on that finds where files belong proposes no names (ADR 0189).
extension NameReviewModelTests {
    @Test func neverAsksAnAddOnForSmartFilingForNames() async {
        _ = addFile("scan.pdf")
        let smartFiling = AddOnDescription(
            id: "smartFiling",
            kind: .smartFiling(
                SmartFilingCapabilities(
                    contentTypes: ["com.adobe.pdf"], neededContent: [.text, .pictureText],
                    contentPages: 3, version: 1)))
        let host = host(modules: [smartFiling, Self.freeDescription])
        let model = await model(host)
        #expect(model.modules.map(\.id) == [Self.free])
        #expect(host.contentRequests.isEmpty)
    }
}
