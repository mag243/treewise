import TreewiseCore
import TreewiseModuleInterface

extension CompletionKeywords {
    /// An add-on's name and the fields it fills, which keywords are made from.
    public typealias AddOnFields = (name: String, fields: [NameTemplate.Field])

    /// The add-ons for names a saved pattern's keywords come from, and those that are off,
    /// whose fields come last in a folded group (ADR 0159), split as `AddOnsInUse` does.
    @MainActor
    public static func addOns(
        _ all: [AddOnDescription], mayWork: (String) -> Bool, preferences: AddOnPreferences
    ) -> (on: [AddOnFields], off: [AddOnFields]) {
        let split = AddOnsInUse.split(all, mayWork: mayWork, preferences: preferences)
        return (split.on.map(fields), split.off.map(fields))
    }

    /// The add-ons for names `host` runs, split as `AddOnsInUse` does.
    @MainActor
    public static func addOns(
        from host: some AddOnHosting, licence: LicenceContext, preferences: AddOnPreferences
    ) async -> (on: [AddOnFields], off: [AddOnFields]) {
        let split = await AddOnsInUse.split(from: host, licence: licence, preferences: preferences)
        return (split.on.map(fields), split.off.map(fields))
    }

    @MainActor
    private static func fields(_ addOn: AddOnDescription) -> AddOnFields {
        (NameReviewText.name(of: addOn), addOn.names.fields)
    }
}
