import Foundation
import Testing
import TreewiseCore

/// A folder's settings as the parts that merge on their own (ADR 0144).
@Suite struct FolderSettingsPartsTests {
    private static var full: FolderSettings {
        var settings = FolderSettings(
            enabledModules: ["dates", "advanced"], templates: ["dates": "{date} {text}"])
        settings.moduleOrder = ["advanced", "dates"]
        settings.savedPatternLinks = ["dates": SavedPatternLink(id: "p1", version: 2)]
        settings.alwaysSkipped = ["a.pdf", "b.pdf"]
        settings.newFolders = .template(id: "t1")
        settings.templateBarClosed = true
        settings.missingFoldersClosed = [["2026", "Tax"]]
        settings.offersNoMissingFolders = true
        settings.namesKeptApart = [["tax", "taxes"]]
        settings.madeFrom = ["t1", "t2"]
        settings.leavesOutUnfilledFields = true
        settings.smartFiling = SmartFilingSource(years: 3, device: "Studio")
        settings.smartFiling?.leftOut = [["{year}", "Accountant"], ["Old"]]
        settings.smartFiling?.keptIn = [["{year}", "Copies"]]
        settings.smartFiling?.copies = [["{year}", "Accountant"], ["{year}", "Copies"]]
        settings.smartFiling?.leftOutNames = ["*backup*", "Old"]
        settings.declinedRepairs = [SpellingRepair.declineKey(name: "a b.pdf", repaired: "a c.pdf")]
        return settings
    }

    @Test func readsBackFromItsParts() {
        #expect(FolderSettings(syncParts: Self.full.syncParts) == Self.full)
    }

    @Test func aModulesTemplateAndThePatternItCameFromAreOnePart() {
        let parts = Self.full.syncParts
        #expect(parts["module/dates"] != nil)
        #expect(!parts.keys.contains { $0.hasPrefix("templates") || $0.hasPrefix("savedPattern") })
    }

    @Test func aFolderNotPointedAtHasNoPartsOfSmartFiling() {
        var settings = Self.full
        settings.smartFiling = nil
        #expect(!settings.syncParts.keys.contains { $0.hasPrefix("smartFiling") })
        #expect(FolderSettings(syncParts: settings.syncParts) == settings)
    }

    @Test func allYearsReadsBackAsAllYears() {
        var settings = Self.full
        settings.smartFiling?.years = nil
        #expect(FolderSettings(syncParts: settings.syncParts) == settings)
    }

    @Test func twoDevicesLeavingOutDifferentFoldersKeepBoth() {
        var mac = Self.full
        mac.smartFiling?.setReads(["Mac"], false)
        var other = Self.full
        other.smartFiling?.setReads(["Other"], false)
        let merged = mac.syncParts.merging(other.syncParts) { first, _ in first }
        let leftOut = FolderSettings(syncParts: merged)?.smartFiling?.leftOut
        #expect(leftOut?.isSuperset(of: [["Mac"], ["Other"], ["Old"]]) == true)
    }

    /// A folder left out on one device and taken off the list on another is off the list.
    @Test func whatIsLeftOutDoesNotPointAtAFolder() {
        var parts = Self.full.syncParts
        parts["smartFiling"] = nil
        #expect(FolderSettings(syncParts: parts)?.smartFiling == nil)
    }

    @Test func eachSkippedFileIsAPartOfItsOwn() {
        var one = Self.full
        one.alwaysSkipped.insert("c.pdf")
        let changes = SyncParts.changes(
            of: .folder("X"), from: Self.full.syncParts, to: one.syncParts)
        #expect(changes == [SyncKey(.folder("X"), "alwaysSkipped/c.pdf"): .bool(true)])
    }

    @Test func savingTheSameSettingsAgainChangesNoPart() {
        let again =
            FolderSettings(syncParts: Self.full.syncParts)
            ?? FolderSettings(
                enabledModules: [], templates: [:])
        #expect(
            SyncParts.changes(of: .folder("X"), from: Self.full.syncParts, to: again.syncParts)
                .isEmpty)
    }

    @Test func twoDevicesSkippingDifferentFilesKeepBoth() {
        var mac = Self.full.syncParts
        var ipad = Self.full.syncParts
        mac["alwaysSkipped/mac.pdf"] = .bool(true)
        ipad["alwaysSkipped/ipad.pdf"] = .bool(true)
        let merged = mac.merging(ipad) { first, _ in first }
        let settings = FolderSettings(syncParts: merged)
        #expect(settings?.alwaysSkipped.isSuperset(of: ["mac.pdf", "ipad.pdf"]) == true)
    }

    @Test func partsItDoesNotKnowAreLeftOut() {
        var parts = Self.full.syncParts
        parts["somethingNew"] = .string("x")
        #expect(FolderSettings(syncParts: parts) == Self.full)
    }
}
