import TreewiseCore
import TreewiseModuleInterface

/// Why a proposed name leaves fields open, for the panel beside the overview's list
/// (ADR 0159).
public enum GapReason: Hashable, Sendable {
    /// Fields that an add-on that does not work now fills, by that add-on's name; nil when
    /// no add-on Treewise knows fills them.
    case filledByAddOnThatIsOff([String], String?)
    /// Fields the add-on that made the name reads from the document, which it found no
    /// value for.
    case notFound([String])
    /// Fields the add-on that made the name fills from elsewhere than the document, as
    /// `{text}` from the current name, which it has no value for.
    case noValue([String])
}

extension NameReviewModel {
    /// Whether this folder's names leave out the fields no add-on that works fills.
    public var leavesOutUnfilledFields: Bool { settings.leavesOutUnfilledFields }

    /// Whether leaving them out would change anything: an add-on that is on has such a
    /// field in its pattern, so the folder's checkbox shows (ADR 0159).
    public var mayLeaveOutUnfilledFields: Bool {
        modules.contains { $0.isOn && !unfilledKeys(of: $0).isEmpty }
    }

    /// Turns leaving out such fields on or off for this folder.
    public func leaveOutUnfilledFields(_ on: Bool) async {
        guard settings.leavesOutUnfilledFields != on else { return }
        settings.leavesOutUnfilledFields = on
        replan()
    }

    /// Why the current name of a row leaves fields open: the fields of an add-on that does
    /// not work, grouped by that add-on, then those the add-on that made it found nothing
    /// for in the document, then those it has no value for from elsewhere.
    public func gapReasons(of entry: NameProposalSession.Entry) -> [GapReason] {
        guard let module = module(of: entry) else { return [] }
        var byAddOn: [(name: String?, keys: [String])] = []
        var notFound: [String] = []
        var noValue: [String] = []
        for key in entry.currentGaps {
            if Self.fills(module.description, key) {
                if Self.isReadFromTheDocument(key) {
                    notFound.append(key)
                } else {
                    noValue.append(key)
                }
                continue
            }
            let name = modules.first { Self.fills($0.description, key) }?.description.name
            if let index = byAddOn.firstIndex(where: { $0.name == name }) {
                byAddOn[index].keys.append(key)
            } else {
                byAddOn.append((name, [key]))
            }
        }
        return byAddOn.map { .filledByAddOnThatIsOff($0.keys, $0.name) }
            + (notFound.isEmpty ? [] : [.notFound(notFound)])
            + (noValue.isEmpty ? [] : [.noValue(noValue)])
    }

    /// Whether the field of this key takes its value from a document's contents: the fields
    /// only contents give, and a date or a period that says so (ADR 0159, ADR 0207).
    static func isReadFromTheDocument(_ key: String) -> Bool {
        if NameTemplate.Field.fromContents.contains(where: { $0.valueKey == key }) { return true }
        return key.hasSuffix(":" + NameTemplate.Field.Source.content.rawValue)
    }

    /// The add-ons that are off for this folder, as without a licence, besides the one whose
    /// pattern is edited: their fields come last in its completion list, folded (ADR 0159).
    public func offAddOns(besides id: String) -> [CompletionKeywords.AddOnFields] {
        modules.filter { $0.id != id && (!$0.isOn || !mayWork($0.id)) }.map {
            (NameReviewText.name(of: $0), $0.description.names.fields)
        }
    }

    /// The fields this folder leaves out of a row's name, for the panel to say so.
    public func leftOutFields(of entry: NameProposalSession.Entry) -> [String] {
        guard settings.leavesOutUnfilledFields, let module = module(of: entry) else { return [] }
        return unfilledKeys(of: module)
    }

    /// The template a module's names are made and read with: its own, a plain `{kind}`
    /// written in the folder's language, or without the fields it cannot fill when the
    /// folder leaves them out.
    func namingTemplate(of module: NameReviewModule) -> NameTemplate? {
        guard let template = module.template?.writingKinds(in: kindLanguage) else { return nil }
        guard settings.leavesOutUnfilledFields else { return template }
        let keys = unfilledKeys(of: module)
        return keys.isEmpty ? template : template.leavingOut(Set(keys)) ?? template
    }

    /// The language a plain `{kind}` is written in here: the one most kind words in the
    /// folder's names are in, else the app's (ADR 0171).
    var kindLanguage: String { folderNames.kindLanguage ?? DocumentKind.appLanguage }

    /// The fields of a module's pattern that it cannot fill.
    func unfilledKeys(of module: NameReviewModule) -> [String] {
        module.template?.fieldKeys.filter { !Self.fills(module.description, $0) } ?? []
    }

    private func module(of entry: NameProposalSession.Entry) -> NameReviewModule? {
        guard let id = entry.currentProposal?.moduleIDs.first else { return nil }
        return modules.first { $0.id == id }
    }

    /// Whether an add-on fills the field of this key: Treewise's own fields always, a
    /// field it lists, the file's date for any add-on with a date, and a period of the
    /// document's date for one that gives that date.
    static func fills(_ description: AddOnDescription, _ key: String) -> Bool {
        let name = key.split(separator: ":").first.map(String.init) ?? key
        if key == name || name == NameTemplate.Field.folder.name,
            NameTemplate.Field.suppliedByTreewise.contains(where: { $0.name == name })
        {
            return true
        }
        let fields = description.names.fields
        if NameTemplate.Field.periods.contains(where: { $0.name == name }) {
            return !isReadFromTheDocument(key)
                || fields.contains { $0.kind == .date && $0.source == .content }
        }
        if fields.contains(where: { $0.valueKey == key }) { return true }
        let fileDate = NameTemplate.Field(name: "date", kind: .date, source: .file).valueKey
        return key == fileDate && fields.contains { $0.name == "date" && $0.source == nil }
    }
}
