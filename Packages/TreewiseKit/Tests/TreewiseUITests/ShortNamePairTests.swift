import Testing
import TreewiseUI

/// An old and a new name side by side, in the room both have together.
@Suite struct ShortNamePairTests {
    private static let long = "Receipts and bills of the household kept for the yearly tax return"
    private static let other = "Letters and agreements about the maintenance of the building"

    private func pair(_ old: String, _ new: String, room: Double) -> (String, String) {
        let pair = ShortName.pair(old, new, room: room) { Double($0.count) }
        return (pair.old, pair.new)
    }

    @Test func namesThatFitStay() {
        #expect(pair("Receipts", "Bills", room: 13) == ("Receipts", "Bills"))
    }

    @Test func aShortNameLeavesItsRoomToTheLongOne() {
        let (old, new) = pair("Receipts", Self.long, room: 50)
        #expect(old == "Receipts")
        #expect(new.hasPrefix("Receipts and") && new.hasSuffix("tax return"))
        #expect(new.count <= 42 && new.count > 30)
        let (from, to) = pair(Self.long, "Bills", room: 50)
        #expect(to == "Bills")
        #expect(from.count <= 45 && from.count > 33)
    }

    @Test func twoLongNamesShareTheRoom() {
        let (old, new) = pair(Self.other, Self.long, room: 60)
        #expect(old.hasPrefix("Letters") && old.hasSuffix("building") && old.count <= 30)
        #expect(new.hasPrefix("Receipts") && new.hasSuffix("return") && old.count + new.count <= 60)
    }
}
