import Foundation
import TreewiseCore

/// What files get when they are filed together in one folder: the folder's pattern, and
/// each file's name with the parts the pattern's fields filled in (ADR 0188).
public struct SmartFilingNaming: Hashable, Sendable {
    /// A part of a name a field of the pattern filled in, with the colour of its field.
    public struct Mark: Hashable, Sendable {
        /// Where it sits in the name, in UTF-16 units, as text views count.
        public let range: NSRange
        /// Its field's place among the fields of the pattern, which picks its colour.
        public let colorIndex: Int

        public init(range: NSRange, colorIndex: Int) {
            self.range = range
            self.colorIndex = colorIndex
        }
    }

    /// A file's name there, as a person reads it, and its marks.
    public struct Name: Hashable, Sendable {
        public let text: String
        /// The parts fields filled in; none where the name is not the pattern's.
        public let marks: [Mark]

        public init(_ text: String, marks: [Mark] = []) {
            self.text = text
            self.marks = marks
        }
    }

    /// The folder's pattern, as the user wrote it; nil where the folder shows none.
    public let pattern: String?
    /// The name of each file.
    public let names: [FileItem.ID: Name]
    /// The folder's settings with the pattern recognized there, which become its own once
    /// a file is filed by it (ADR 0195); nil where the folder keeps a pattern already.
    public let settingsToKeep: FolderSettings?
    /// Why the folder has no pattern, as Suggest Names says it (ADR 0194); nil where it has
    /// one.
    public let withoutPattern: String?

    public init(
        pattern: String? = nil, names: [FileItem.ID: Name], settingsToKeep: FolderSettings? = nil,
        withoutPattern: String? = nil
    ) {
        self.pattern = pattern
        self.names = names
        self.settingsToKeep = settingsToKeep
        self.withoutPattern = withoutPattern
    }

    /// Names without a pattern or marks.
    public init(_ names: [FileItem.ID: String]) {
        self.init(names: names.mapValues { Name($0) })
    }
}
