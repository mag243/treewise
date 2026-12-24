import Testing
import TreewiseUI

/// A long name in a list, a title or a question keeps its start and its end.
@Suite struct ShortNameTests {
    @Test func aNameThatFitsStays() {
        #expect(ShortName.text("Administration") == "Administration")
        #expect(ShortName.text("abcde", most: 5) == "abcde")
    }

    @Test(arguments: [
        (30, "Letters and … of the building"), (24, "Letters and … building"),
        (20, "Letters … building"),
    ])
    func aLongNameLosesWholeWordsFromItsMiddle(most: Int, short: String) {
        let name = "Letters and agreements about the maintenance of the building"
        #expect(ShortName.text(name, most: most) == short)
    }

    @Test func aNameWithoutSpacesIsCutInside() {
        #expect(ShortName.text("abcdefgh", most: 5) == "ab…gh")
        #expect(ShortName.text("abcdefgh", most: 6) == "abc…gh")
    }

    @Test func wordsTooLongForTheRoomAreCutInside() {
        #expect(ShortName.text("abcdefgh ijklmnop", most: 7) == "abc…nop")
    }

    /// The same with a width: whatever the caller says fits.
    @Test func keepsWhatFits() {
        let short = ShortName.text("one two three four five") { $0.count <= 14 }
        #expect(short == "one two … five")
        #expect(ShortName.text("one") { _ in false } == "…", "never nothing at all")
    }
}
