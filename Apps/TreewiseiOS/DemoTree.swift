#if DEBUG
    import Foundation
    import TreewiseFileSystem

    /// The folders of the App Store's screenshots (ADR 0118, ADR 0145), in Debug builds only:
    /// the sample files' tree (`SampleTree`) without its invoices, in English, Dutch or German
    /// as the run's first preferred language says, with the kinds of the listing; a file whose
    /// kind Treewise cannot make whole is sparse, with its size and no content. With it come a
    /// template in each language for New Folders from Template, favorites and a recent target.
    enum DemoTree {
        /// The template's name in each language.
        private static let templateName = SampleTree.Name(
            en: "Household Year", nl: "Huishoudjaar", de: "Haushaltsjahr")
        private static let templateFolders = [
            SampleTree.Name(en: "Tax", nl: "Belasting", de: "Steuern"),
            SampleTree.Name(en: "Insurance", nl: "Verzekeringen", de: "Versicherungen"),
            SampleTree.Name(en: "Receipts", nl: "Bonnetjes", de: "Belege"),
        ]

        /// The language the names are in: the run's first preferred one of en, nl and de.
        static var language: String {
            let first = Locale.preferredLanguages.first.map { Locale(identifier: $0) }
            return first?.language.languageCode?.identifier ?? "en"
        }

        private static var entries: [SampleTree.Entry] {
            SampleTree.entries.filter { !$0.isForSamplesOnly }
        }

        /// The time the screenshots' status bar shows, which the files' ages count back from.
        private static let clock = (hour: 9, minute: 41)

        /// Today at the status bar's time, so the list and the status bar agree.
        private static var moment: Date {
            Calendar.current.date(
                bySettingHour: clock.hour, minute: clock.minute, second: 0, of: .now) ?? .now
        }

        /// Makes the tree in `folder` unless it is there, and returns its added folders.
        static func make(in folder: URL) throws -> [URL] {
            let language = language
            let manager = FileManager.default
            let now = moment
            let tops = SampleTree.tops.map { folder.appendingPathComponent($0.text(in: language)) }
            if tops.allSatisfy({ manager.fileExists(atPath: $0.path) }) { return tops }
            for top in tops {
                try manager.createDirectory(at: top, withIntermediateDirectories: true)
            }
            let entries = entries.map { entry in
                (
                    entry: entry,
                    url: entry.path.reduce(folder) {
                        $0.appendingPathComponent($1.text(in: language))
                    }
                )
            }
            for (entry, url) in entries {
                if entry.isFolder {
                    try manager.createDirectory(at: url, withIntermediateDirectories: true)
                } else {
                    try write(entry, to: url)
                }
            }
            // A file written into a folder changes the folder's date, so dates come last,
            // the deepest first.
            for (entry, url) in entries.sorted(by: { $0.entry.path.count > $1.entry.path.count }) {
                try manager.setAttributes(
                    [.modificationDate: now - entry.age], ofItemAtPath: url.path)
            }
            return tops
        }

        private static func write(_ entry: SampleTree.Entry, to url: URL) throws {
            if url.pathExtension == "jpg" {
                try SamplePhoto.jpeg(named: url.lastPathComponent, captured: entry.captured)
                    .write(to: url)
            } else if ["txt", "md"].contains(url.pathExtension) {
                let line = "\(url.deletingPathExtension().lastPathComponent)\n"
                let lines = max(1, entry.bytes / line.utf8.count)
                try Data(String(repeating: line, count: lines).utf8).write(to: url)
            } else {
                FileManager.default.createFile(atPath: url.path, contents: nil)
                let handle = try FileHandle(forWritingTo: url)
                try handle.truncate(atOffset: UInt64(entry.bytes))
                try handle.close()
            }
        }

        /// The folders Favorites shows, in `folder`'s tree: none the walk finds by name, as
        /// a favorite's row has its folder's name.
        static func favorites(in folder: URL) -> [URL] {
            let language = language
            return [SampleTree.invoices, SampleTree.travel, SampleTree.recipes].map {
                folder.appendingPathComponent(SampleTree.documents.text(in: language))
                    .appendingPathComponent($0.text(in: language))
            }
        }

        /// The folder Move to… shows among the recent targets (ADR 0147), as though the
        /// user had put a file there before: the documents' archive.
        static func recentTargets(in folder: URL) -> [URL] {
            let language = language
            return [
                folder.appendingPathComponent(SampleTree.documents.text(in: language))
                    .appendingPathComponent(SampleTree.archive.text(in: language))
            ]
        }

        /// Keeps the template in `folder`, the run's templates, unless it is there.
        static func seedTemplate(in folder: URL) throws {
            let file = folder.appendingPathComponent("household-year.json")
            guard !FileManager.default.fileExists(atPath: file.path) else { return }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let language = language
            let template: [String: Any] = [
                "format": 1, "id": "household-year", "name": templateName.text(in: language),
                "root": [
                    "name": "{year}",
                    "folders": templateFolders.map { ["name": $0.text(in: language)] },
                ],
            ]
            try JSONSerialization.data(withJSONObject: template, options: [.sortedKeys])
                .write(to: file)
        }
    }
#endif
