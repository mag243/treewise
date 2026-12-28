import CoreGraphics
import Testing
import TreewiseUI

/// The pictures of the marks on folders, which both apps draw (ADR 0206, ADR 0210).
@Suite struct FolderMarkPictureTests {
    @Test(arguments: [(FolderMark.Kind.pattern, 2), (.template, 3)])
    func aPatternIsTwoLinesAndATemplateThreeBoxes(_ kind: FolderMark.Kind, _ count: Int) {
        #expect(FolderMarkPicture.parts(of: kind).count == count)
    }

    @Test(arguments: [FolderMark.Kind.pattern, .template])
    func thePartsLieInsideTheSquareAndApart(_ kind: FolderMark.Kind) {
        let parts = FolderMarkPicture.parts(of: kind)
        let square = CGRect(x: 0, y: 0, width: 1, height: 1)
        #expect(parts.allSatisfy(square.contains))
        for (index, part) in parts.enumerated() {
            #expect(!parts.dropFirst(index + 1).contains(where: part.intersects))
        }
    }
}
