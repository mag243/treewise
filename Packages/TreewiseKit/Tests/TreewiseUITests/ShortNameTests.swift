import Testing
import TreewiseUI

/// A long name in a title or a question keeps its start and its end.
@Suite struct ShortNameTests {
    @Test func aNameThatFitsStays() {
        #expect(ShortName.text("Administration") == "Administration")
        #expect(ShortName.text("abcde", most: 5) == "abcde")
    }

    @Test func aLongNameLosesItsMiddle() {
        #expect(ShortName.text("abcdefgh", most: 5) == "ab…gh")
        #expect(ShortName.text("abcdefgh", most: 6) == "abc…gh")
        #expect(ShortName.text(String(repeating: "a", count: 200)).count == ShortName.most)
    }

    @Test func noSpaceStandsBesideTheGap() {
        #expect(ShortName.text("ab  efgh", most: 6) == "ab…gh")
    }
}
