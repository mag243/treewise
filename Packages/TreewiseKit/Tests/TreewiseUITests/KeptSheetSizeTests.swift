import CoreGraphics
import Testing
import TreewiseUI

/// A sheet the user made larger opens as large the next time, where it fits.
@MainActor
@Suite struct KeptSheetSizeTests {
    private let least = CGSize(width: 560, height: 400)
    private let most = CGSize(width: 1200, height: 800)
    private let store = MemorySettingsStore()
    private var size: KeptSheetSize { KeptSheetSize(key: "report", store: store) }

    @Test func aSheetNeverResizedOpensAsSmallAsItsContents() {
        #expect(size.opening(least: least, most: most) == least)
    }

    @Test func theSizeTheUserGaveItComesBack() {
        size.keep(CGSize(width: 700, height: 650))
        #expect(size.opening(least: least, most: most) == CGSize(width: 700, height: 650))
    }

    @Test func aSizeFromALargerScreenIsCutToThisOne() {
        size.keep(CGSize(width: 2000, height: 650))
        #expect(size.opening(least: least, most: most) == CGSize(width: 1200, height: 650))
    }

    @Test func theContentsAlwaysFit() {
        size.keep(CGSize(width: 700, height: 300))
        #expect(size.opening(least: least, most: most) == CGSize(width: 700, height: 400))
        let low = CGSize(width: 1200, height: 350)
        #expect(size.opening(least: least, most: low).height == 400)
    }

    @Test func aSheetWithASizeToStartWithOpensInItUntilResized() {
        let first = CGSize(width: 780, height: 900)
        #expect(
            size.opening(least: least, most: most, first: first) == CGSize(width: 780, height: 800))
        size.keep(CGSize(width: 600, height: 500))
        #expect(
            size.opening(least: least, most: most, first: first) == CGSize(width: 600, height: 500))
    }

    @Test func eachSheetKeepsItsOwn() {
        size.keep(CGSize(width: 700, height: 650))
        let other = KeptSheetSize(key: "folders", store: store)
        #expect(other.opening(least: least, most: most) == least)
    }

    @Test(arguments: ["", "wide", "700", "700x", "nanxinf"])
    func aTextThatIsNoSizeIsLeftAlone(text: String) {
        store.setSetting(text, for: "report")
        #expect(size.opening(least: least, most: most) == least)
    }
}
