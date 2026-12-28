import Foundation
import TreewiseCore

/// What the bar above a folder's list shows, for both apps (ADR 0211): which of its offers,
/// in which words, and the ways to close it.
extension TemplateBarModel {
    /// One of the bar's offers.
    public enum Finding: Hashable, Sendable {
        /// A template's folders, or last year's, in an empty folder (ADR 0094, ADR 0097).
        case empty(Offer)
        /// The folders of the year before that a year's folder lacks (ADR 0102).
        case missing(MissingOffer)
        /// A missing folder nearly named as one there, asked about (ADR 0139).
        case lookalike(Lookalike)
    }

    /// A way to close the bar.
    public enum Closing: Hashable, Sendable {
        case theseFolders
        case forThisFolder
        /// For every folder in the folder above.
        case inFolderAbove(FileItem)
    }

    /// What the bar shows, with the ways to close it.
    public struct Found: Hashable, Sendable {
        public let finding: Finding
        public let closing: [Closing]
    }

    /// What the bar looks at: the folder, whether it is empty, and for a year's own folder,
    /// whose missing folders change with them, the names of what it holds.
    public struct LookedAt: Hashable, Sendable {
        let folder: FileItem.ID?
        let isEmpty: Bool
        let names: Set<String>

        public init(folder: FileItem?, items: [FileItem]) {
            let isYears = folder.flatMap { YearFolders.ownYear(of: $0.id) } != nil
            self.folder = folder?.id
            isEmpty = items.isEmpty
            names = isYears ? Set(items.map(\.name)) : []
        }
    }

    /// What the bar shows in `folder`, which `isEmpty` or not; nil when it shows nothing.
    public func find(in folder: FileItem, isEmpty: Bool) async -> Found? {
        if isEmpty {
            guard let offer = await offer(in: folder) else { return nil }
            var closing: [Closing] = [.forThisFolder]
            // A location's own top folder has none above that the app can read.
            if let parent = folder.parentID, let above = try? await fileSystem.item(at: parent) {
                closing.append(.inFolderAbove(above))
            }
            return Found(finding: .empty(offer), closing: closing)
        }
        guard let offer = await missing(in: folder) else { return nil }
        let lookalike = await lookalike(for: offer)
        return Found(
            finding: lookalike.map(Finding.lookalike) ?? .missing(offer),
            closing: [.theseFolders, .forThisFolder])
    }

    /// Closes the bar that shows `found` in the way chosen.
    public func close(_ found: Found, _ closing: Closing) async {
        switch (found.finding, closing) {
        case (_, .inFolderAbove(let above)): await offerNothing(in: above.id)
        case (.empty(let offer), _): await close(in: offer.folder.id)
        case (.missing(let offer), .theseFolders): await closeMissing(offer)
        case (.missing(let offer), .forThisFolder): await offerNoMissing(in: offer.folder.id)
        case (.lookalike(let lookalike), .theseFolders): await closeMissing(lookalike.offer)
        case (.lookalike(let lookalike), .forThisFolder):
            await offerNoMissing(in: lookalike.offer.folder.id)
        }
    }

    /// The name of the folder at `id`.
    public static func name(of id: FileItem.ID) -> String {
        id.rawValue.split(separator: "/").last.map(String.init) ?? ""
    }
}

extension TemplateBarRule.Source {
    /// The name of the template, or of the year's folder.
    @MainActor public var name: String {
        switch self {
        case .yearBefore(let id): TemplateBarModel.name(of: id)
        case .template(let template): template.name
        }
    }
}

extension TemplateBarModel.Finding {
    /// The bar's line.
    @MainActor
    public func text(locale: Locale) -> String {
        let bundle = Bundle.module.localizationBundle(for: locale)
        switch self {
        case .empty(let offer):
            return String(
                localized:
                    "\(offer.folder.name) is empty. Create the folders of \(offer.source.name) here?",
                bundle: bundle, locale: locale)
        case .missing(let offer):
            let before = TemplateBarModel.name(of: offer.yearBefore)
            return String(
                localized:
                    "\(offer.folder.name) lacks \(offer.missing.paths.count) folders of \(before).",
                bundle: bundle, locale: locale)
        case .lookalike(let lookalike):
            let missing = Self.years(lookalike.missingYears, locale)
            let present = Self.years(lookalike.presentYears, locale)
            return String(
                localized:
                    "“\(lookalike.missingName)” in \(missing) looks like “\(lookalike.presentName)” in \(present).",
                bundle: bundle, locale: locale)
        }
    }

    /// The most years a line names one by one; more are named by their first and last.
    private static var yearsListed: Int { 3 }

    /// `2025`, `2023, 2024 and 2025`, or `2019–2025` for more years.
    private static func years(_ years: [Int], _ locale: Locale) -> String {
        let names = years.map(String.init)
        guard names.count > yearsListed, let first = names.first, let last = names.last else {
            return names.formatted(.list(type: .and).locale(locale))
        }
        return "\(first)–\(last)"
    }
}

extension TemplateBarModel.Closing {
    /// The menu item that closes the bar this way.
    public func title(locale: Locale) -> String {
        let bundle = Bundle.module.localizationBundle(for: locale)
        return switch self {
        case .theseFolders:
            String(localized: "Don’t Show These Folders", bundle: bundle, locale: locale)
        case .forThisFolder:
            String(localized: "Don’t Show for This Folder", bundle: bundle, locale: locale)
        case .inFolderAbove(let above):
            String(localized: "Don’t Show in \(above.name)", bundle: bundle, locale: locale)
        }
    }
}

extension TemplateBarModel.Lookalike {
    /// One of the two names to keep: Rename in All Years on a folder with the other name.
    public struct Rename: Hashable, Sendable {
        /// The folder renamed, in all its years.
        public let folder: FileItem
        /// The name it gets.
        public let name: String
        /// The years with a folder renamed.
        let years: [Int]

        /// `Rename in 2027 to “Insurance”`, or `Rename in 4 Years to …`.
        public func title(locale: Locale) -> String {
            let bundle = Bundle.module.localizationBundle(for: locale)
            guard years.count == 1, let year = years.first else {
                return String(
                    localized: "Rename in \(years.count) Years to “\(name)”", bundle: bundle,
                    locale: locale)
            }
            return String(
                localized: "Rename in \(String(year)) to “\(name)”", bundle: bundle,
                locale: locale)
        }
    }

    /// The two names to choose from, the one in the most years first.
    public var renames: [Rename] {
        let toPresent = Rename(folder: missingFolder, name: presentName, years: missingYears)
        let toMissing = Rename(folder: presentFolder, name: missingName, years: presentYears)
        return presentFirst ? [toPresent, toMissing] : [toMissing, toPresent]
    }
}
