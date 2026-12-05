import Testing
import TreewiseCore

/// What a review looks at, and what it reads (ADR 0057).
@Suite struct NameReviewRulesTests {
    private static let fields = [
        NameTemplate.Field(name: "number", kind: .number),
        NameTemplate.Field(name: "text", kind: .text), .folder,
    ]

    private func modules() throws -> [NameReviewRules.Module] {
        [
            .init(
                id: "paid",
                template: try NameTemplate.parse("Inv {number}", fields: Self.fields).get()),
            .init(
                id: "free",
                template: try NameTemplate.parse("Doc {text}", fields: Self.fields).get()),
        ]
    }

    private func plan(
        _ name: String, kind: ItemKind = .file, scope: NameReviewRules.Scope = .wholeFolder,
        handledBy: [String] = ["paid", "free"], alwaysSkipped: Set<String> = []
    ) throws -> NameReviewRules.Plan? {
        NameReviewRules.plan(
            for: .init(name: name, kind: kind, handledBy: handledBy),
            in: .init(name: "Folder", alwaysSkipped: alwaysSkipped), scope: scope,
            modules: try modules())
    }

    /// A name with the folder above its own fits `{folder:2}` (ADR 0089).
    @Test func aNameFitsTheFolderAboveItsOwn() throws {
        let template = try NameTemplate.parse(
            "{folder:2} {text}", fields: Self.fields + [.folder]
        ).get()
        let plan = NameReviewRules.plan(
            for: .init(name: "Acme Invoice.pdf", kind: .file, handledBy: ["m"]),
            in: .init(name: "2026", alwaysSkipped: [], foldersAbove: ["Acme"]),
            scope: .wholeFolder, modules: [.init(id: "m", template: template)])
        #expect(plan?.fittingModules == ["m"])
    }

    @Test(arguments: [ItemKind.folder, .volume, .cloud, .computer, .home])
    func aWholeFolderLeavesContainersOut(_ kind: ItemKind) throws {
        #expect(try plan("Sub", kind: kind) == nil)
    }

    @Test func aWholeFolderTakesAPackage() throws {
        #expect(try plan("App.app", kind: .package) != nil)
    }

    /// Suggest Names names files; a folder in a selection is left out (ADR 0137).
    @Test func aSelectionLeavesAFolderOut() throws {
        #expect(try plan("Sub", kind: .folder, scope: .selection) == nil)
    }

    @Test func aFileThatDoesNotFitGoesToEveryModuleThatHandlesIt() throws {
        let plan = try plan("scan.pdf")
        #expect(plan?.modulesToAsk == ["paid", "free"])
        #expect(plan?.isHidden == false)
    }

    @Test func onlyModulesThatHandleAFileAreAsked() throws {
        #expect(try plan("scan.pdf", handledBy: ["free"])?.modulesToAsk == ["free"])
    }

    @Test func aFileNoModuleHandlesIsOutOfScope() throws {
        let plan = try plan("scan.pdf", handledBy: [])
        #expect(plan?.isOutOfScope == true)
        #expect(plan?.modulesToAsk.isEmpty == true)
    }

    @Test func aWholeFolderDoesNotReadAFileThatFits() throws {
        let plan = try plan("Inv 12.pdf")
        #expect(plan?.fittingModules == ["paid"])
        #expect(plan?.modulesToAsk.isEmpty == true)
        #expect(plan?.isHidden == true)
    }

    @Test func aFileFitsWhenOneModuleThatHandlesItAgrees() throws {
        #expect(try plan("Doc x.pdf")?.fittingModules == ["free"])
    }

    @Test func aModuleThatDoesNotHandleAFileDoesNotMakeItFit() throws {
        #expect(try plan("Inv 12.pdf", handledBy: ["free"])?.fittingModules.isEmpty == true)
    }

    /// A selected file that fits is still read: its proposals are options behind its own
    /// name (ADR 0138).
    @Test func aSelectionReadsAFileThatFits() throws {
        let plan = try plan("Inv 12.pdf", scope: .selection)
        #expect(plan?.fittingModules == ["paid"])
        #expect(plan?.modulesToAsk == ["paid", "free"])
        #expect(plan?.isHidden == false)
    }

    @Test func aSelectionReadsAFileThatDoesNotFit() throws {
        #expect(try plan("scan.pdf", scope: .selection)?.modulesToAsk == ["paid", "free"])
    }

    /// Names with a period of their own fit `{seq}` (ADR 0064, 0138).
    @Test(arguments: [
        "2026.03.18 Belastingdienst - Loonheffing 2026.02.pdf",
        "2026.04.16 Belastingdienst - Omzetbelasting 2026.Q1.pdf",
    ])
    func aNameWithItsOwnPeriodFits(_ name: String) throws {
        let template = try NameTemplate.parse(
            "{date:yyyy.MM.dd} {folder} - "
                + "<Loonheffing {year}.{seq:12}|Omzetbelasting {year}.Q{seq:4}>",
            fields: [NameTemplate.Field(name: "date", kind: .date), .folder, .year, .seq]
        ).get()
        let plan = NameReviewRules.plan(
            for: .init(name: name, kind: .file, handledBy: ["m"]),
            in: .init(name: "Belastingdienst", alwaysSkipped: []), scope: .selection,
            modules: [.init(id: "m", template: template)])
        #expect(plan?.fittingModules == ["m"])
    }

    @Test func aWholeFolderHidesAFileAlwaysSkipped() throws {
        let plan = try plan("scan.pdf", alwaysSkipped: ["scan.pdf"])
        #expect(plan?.isHidden == true)
        #expect(plan?.isAlwaysSkipped == true)
        #expect(plan?.modulesToAsk.isEmpty == true)
    }

    @Test func aSelectionTreatsAFileAlwaysSkippedLikeAnyOther() throws {
        let plan = try plan("scan.pdf", scope: .selection, alwaysSkipped: ["scan.pdf"])
        #expect(plan?.isHidden == false)
        #expect(plan?.modulesToAsk == ["paid", "free"])
    }

    @Test func straySpacesThatOtherwiseFitGetARepairAndNoReading() throws {
        let plan = try plan("Inv  12.pdf")
        #expect(
            plan?.repair
                == NameProposal(
                    name: "Inv 12.pdf", moduleID: NameProposal.treewiseID, repair: .spaces))
        #expect(plan?.fittingModules.isEmpty == true)
        #expect(plan?.modulesToAsk.isEmpty == true)
        #expect(plan?.isHidden == false)
    }

    @Test func straySpacesInANameThatDoesNotFitGetNoRepair() throws {
        let plan = try plan("other  name.pdf")
        #expect(plan?.repair == nil)
        #expect(plan?.modulesToAsk == ["paid", "free"])
    }

    /// A name that fits with a typo in its sender (ADR 0169).
    private func spellingPlan(
        scope: NameReviewRules.Scope = .wholeFolder, declined: Set<String> = []
    ) throws -> NameReviewRules.Plan? {
        let fields = [NameTemplate.Field(name: "sender", kind: .text)] + Self.fields
        let template = try NameTemplate.parse("{sender} - {text}", fields: fields).get()
        return NameReviewRules.plan(
            for: .init(name: "Ab Lumun Advies - Offerte.pdf", kind: .file, handledBy: ["m"]),
            in: .init(name: "Folder", alwaysSkipped: [], declinedRepairs: declined),
            scope: scope, modules: [.init(id: "m", template: template)],
            found: ["m": ["sender": .text("Ab Lumen Advies")]])
    }

    @Test func aFittingNameWithATypoGetsARepairAboveTheLine() throws {
        let plan = try spellingPlan()
        #expect(
            plan?.repair
                == NameProposal(
                    name: "Ab Lumen Advies - Offerte.pdf", moduleID: NameProposal.treewiseID,
                    repair: .spelling))
        #expect(plan?.repairsSpelling == true)
        #expect(plan?.isHidden == false)
        #expect(plan?.fittingModules == ["m"])
    }

    @Test func aRepairTheUserSkippedIsNotOfferedAgain() throws {
        let key = SpellingRepair.declineKey(
            name: "Ab Lumun Advies - Offerte.pdf", repaired: "Ab Lumen Advies - Offerte.pdf")
        let plan = try spellingPlan(declined: [key])
        #expect(plan?.repair == nil)
        #expect(plan?.isHidden == true)
    }

    @Test func aNameWithoutWhatItsDocumentGaveGetsNoSpellingRepair() throws {
        let plan = try plan("Inv 12.pdf")
        #expect(plan?.repairsSpelling == false)
        #expect(plan?.isHidden == true)
    }

    @Test func aNameWithADotAndNoExtensionCanFit() throws {
        let template = try NameTemplate.parse("{text} Permit", fields: Self.fields).get()
        let plan = NameReviewRules.plan(
            for: .init(name: "2026.04.28 Permit", kind: .file, handledBy: ["m"]),
            in: .init(name: "Folder", alwaysSkipped: []), scope: .wholeFolder,
            modules: [.init(id: "m", template: template)])
        #expect(plan?.fittingModules == ["m"])
    }

    @Test func recognizesTheFolderName() throws {
        let template = try NameTemplate.parse("{folder} {number}", fields: Self.fields).get()
        let plan = NameReviewRules.plan(
            for: .init(name: "Folder 12.pdf", kind: .file, handledBy: ["m"]),
            in: .init(name: "Folder", alwaysSkipped: []), scope: .wholeFolder,
            modules: [.init(id: "m", template: template)])
        #expect(plan?.fittingModules == ["m"])
    }

    @Test func recognizesANameAsItIsShown() throws {
        let template = try NameTemplate.parse("Ref/{number}", fields: Self.fields).get()
        let plan = NameReviewRules.plan(
            for: .init(name: "Ref:12.pdf", kind: .file, handledBy: ["m"]),
            in: .init(name: "Folder", alwaysSkipped: []), scope: .wholeFolder,
            modules: [.init(id: "m", template: template)])
        #expect(plan?.fittingModules == ["m"])
    }
}
