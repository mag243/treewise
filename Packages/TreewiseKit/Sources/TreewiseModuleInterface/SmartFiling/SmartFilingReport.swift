/// How learning from a folder the user pointed at went (ADR 0186, ADR 0189): each document
/// there is asked back as if it were new. A folder stands for that folder in every year.
public struct SmartFilingReport: Hashable, Sendable, Codable {
    /// One folder and how its documents were placed.
    public struct Folder: Hashable, Sendable, Codable {
        /// The folders from the one pointed at down, with `SmartFilingPlace.yearMark` for a year.
        public let folders: [String]
        /// How many documents are there.
        public let documents: Int
        /// How many were asked back: those that say something and are not alone there.
        public let asked: Int
        /// How many of those were placed right, in the folder and its year.
        public let right: Int
        /// What most of its documents would get unasked.
        public let sureness: SmartFilingSureness

        /// Creates it.
        public init(
            folders: [String], documents: Int, asked: Int, right: Int, sureness: SmartFilingSureness
        ) {
            self.folders = folders
            self.documents = documents
            self.asked = asked
            self.right = right
            self.sureness = sureness
        }
    }

    /// Two folders whose documents read alike.
    public struct Mixup: Hashable, Sendable, Codable {
        /// The folder the documents are in.
        public let folders: [String]
        /// The folder they were taken to belong in.
        public let takenFor: [String]
        /// How many documents that were.
        public let documents: Int

        /// Creates it.
        public init(folders: [String], takenFor: [String], documents: Int) {
            self.folders = folders
            self.takenFor = takenFor
            self.documents = documents
        }
    }

    /// The folders, in the order of their names.
    public let folders: [Folder]
    /// The folders taken for one another, the most documents first.
    public let mixups: [Mixup]
    /// The folders whose documents nearly all say what a document in another folder says.
    public let copies: [[String]]

    /// Creates a report.
    public init(folders: [Folder], mixups: [Mixup], copies: [[String]]) {
        self.folders = folders
        self.mixups = mixups
        self.copies = copies
    }

    /// How many documents were asked back.
    public var asked: Int { folders.reduce(0) { $0 + $1.asked } }
    /// How many of those were placed right.
    public var right: Int { folders.reduce(0) { $0 + $1.right } }
}
