import CoreGraphics
import Foundation

/// The samples' two drawn plans (ADR 0178): a garden seen from above, and a flat's rooms
/// with their sizes.
extension SampleDocuments {
    private static let labelSize = 10.0
    /// The points a metre of the flat takes on the page.
    private static let metre = 50.0
    private static let wall = 4.0
    private static let door = 0.7

    // MARK: - The garden

    /// A garden from above: a lawn with a border, a tree, a pond, vegetable beds and a
    /// shed, a terrace at the house, and what grows where.
    func gardenPlan(title: String) -> SamplePage {
        var page = titled(title)
        let (left, top) = (Self.margin, 146.0)
        let (width, height) = (page.size.width - 2 * Self.margin, 400.0)
        func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(x: left + x, y: top + y, width: width, height: height)
        }
        page.fill(rect(0, 0, width, height), .lawn)
        page.fill(rect(0, 0, width, 34), .planting)
        page.fill(rect(0, 0, 34, 300), .planting)
        page.fill(rect(0, 360, width, 40), .house)
        page.fill(rect(140, 290, 200, 70), .stone)
        page.fill(rect(226, 150, 24, 140), .stone)
        page.disc(center: CGPoint(x: left + 238, y: top + 122), radius: 32, .water)
        page.disc(center: CGPoint(x: left + 105, y: top + 190), radius: 44, .tree)
        page.disc(center: CGPoint(x: left + 96, y: top + 180), radius: 26, .planting)
        for bed in 0..<3 {
            page.fill(rect(300 + Double(bed) * 48, 62, 36, 90), .soil)
        }
        page.fill(rect(380, 250, 60, 50), .shed)
        page.stroke(rect(0, 0, width, height), .ink, width: 1)
        let labels: [(SampleTree.Name, CGPoint)] = [
            (SampleTree.border, CGPoint(x: 110, y: 21)),
            (SampleTree.beds, CGPoint(x: 366, y: 52)),
            (SampleTree.pond, CGPoint(x: 238, y: 126)),
            (SampleTree.tree, CGPoint(x: 105, y: 250)),
            (SampleTree.lawn, CGPoint(x: 300, y: 215)),
            (SampleTree.shed, CGPoint(x: 410, y: 279)),
            (SampleTree.terrace, CGPoint(x: 240, y: 330)),
            (SampleTree.house, CGPoint(x: 225, y: 385)),
        ]
        for (label, place) in labels {
            page.centered(
                words(label), x: left + place.x, y: top + place.y, size: Self.labelSize)
        }
        plants(on: &page, from: top + height + 36)
        return page
    }

    /// What grows where, under the garden's drawing.
    private func plants(on page: inout SamplePage, from top: Double) {
        page.text(
            words(SampleTree.plants), x: Self.margin, y: top, size: Self.headingSize,
            font: .bold, color: .accent)
        for (index, plant) in SampleTree.plantList.enumerated() {
            page.text(
                words(plant), x: Self.margin, y: top + Double(index + 1) * 20,
                size: Self.textSize)
        }
    }

    // MARK: - The flat

    /// A flat's rooms inside its walls, with doors and windows, and each room's size.
    func floorPlan(title: String) -> SamplePage {
        var page = titled(title)
        let (left, top) = (Self.margin, 150.0)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: left + x * Self.metre, y: top + y * Self.metre)
        }
        for room in SampleTree.rooms {
            let frame = CGRect(
                origin: point(room.x, room.y),
                size: CGSize(width: room.width * Self.metre, height: room.depth * Self.metre))
            page.fill(frame, .floor)
            page.stroke(frame, .ink, width: Self.wall)
        }
        // A door is a gap in a wall, and a window a light stretch of an outer wall; each
        // from one point to another, in metres.
        let doors = [
            (5.0, 3.3, 5.0, 3.3 + Self.door), (5.8, 3.0, 5.8 + Self.door, 3.0),
            (5.05, 4.2, 5.55, 4.2), (6.6, 4.2, 6.6 + Self.door, 4.2),
            (9.0, 3.25, 9.0, 3.25 + Self.door),
        ]
        for (x, y, endX, endY) in doors {
            page.line(from: point(x, y), to: point(endX, endY), .floor, width: Self.wall + 1)
        }
        let windows = [
            (1.2, 0.0, 3.6, 0.0), (6.0, 0.0, 8.0, 0.0), (1.6, 6.6, 4.0, 6.6), (0.0, 1.2, 0.0, 3.0),
        ]
        for (x, y, endX, endY) in windows {
            page.line(from: point(x, y), to: point(endX, endY), .water, width: Self.wall)
        }
        for room in SampleTree.rooms {
            let middle = point(room.x + room.width / 2, room.y + room.depth / 2)
            page.centered(
                words(room.name), x: middle.x, y: middle.y, size: Self.textSize, font: .bold)
            page.centered(
                "\(metres(room.width)) × \(metres(room.depth)) m", x: middle.x, y: middle.y + 15,
                size: Self.labelSize, color: .grey)
        }
        let line = top + 6.6 * Self.metre + 44
        page.text(words(SampleTree.floorArea), x: left, y: line, size: Self.textSize)
        page.text(words(SampleTree.ceiling), x: left, y: line + 20, size: Self.textSize)
        return page
    }

    /// A length in metres with one decimal, as the language writes it.
    private func metres(_ length: Double) -> String {
        let text = String(format: "%.1f", length)
        return language == "en" ? text : text.replacingOccurrences(of: ".", with: ",")
    }
}

extension SamplePage.Color {
    fileprivate static let lawn = SamplePage.Color(red: 0.78, green: 0.89, blue: 0.7)
    fileprivate static let planting = SamplePage.Color(red: 0.5, green: 0.72, blue: 0.45)
    fileprivate static let tree = SamplePage.Color(red: 0.27, green: 0.52, blue: 0.3)
    fileprivate static let soil = SamplePage.Color(red: 0.62, green: 0.47, blue: 0.33)
    fileprivate static let stone = SamplePage.Color(red: 0.87, green: 0.85, blue: 0.81)
    fileprivate static let water = SamplePage.Color(red: 0.55, green: 0.76, blue: 0.9)
    fileprivate static let house = SamplePage.Color(red: 0.8, green: 0.74, blue: 0.68)
    fileprivate static let shed = SamplePage.Color(red: 0.72, green: 0.6, blue: 0.47)
    fileprivate static let floor = SamplePage.Color(red: 0.97, green: 0.96, blue: 0.93)
}
