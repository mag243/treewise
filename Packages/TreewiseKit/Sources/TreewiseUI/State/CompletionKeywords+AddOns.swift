import TreewiseCore
import TreewiseModuleInterface

extension CompletionKeywords {
    /// An add-on's name and the fields it fills, which keywords are made from.
    public typealias AddOnFields = (name: String, fields: [NameTemplate.Field])

    /// The add-ons for names a saved pattern's keywords come from, and those that are off,
    /// whose fields come last in a folded group (ADR 0159). An add-on is off when it may
    /// not work, as without a licence, or the user turned it off in Settings; one that an
    /// add-on that is on replaces is neither, as its fields are that one's too.
    @MainActor
    public static func addOns(
        _ all: [AddOnDescription], mayWork: (String) -> Bool, preferences: AddOnPreferences
    ) -> (on: [AddOnFields], off: [AddOnFields]) {
        let names = all.filter(\.proposesNames)
        let on = AddOnDescription.offered(names.filter { mayWork($0.id) })
            .filter { preferences.isOn($0.id) }
        let onIDs = Set(on.map(\.id))
        let replaced = Set(on.flatMap(\.names.replaces))
        let off = names.filter { !onIDs.contains($0.id) && !replaced.contains($0.id) }
        return (on.map(fields), off.map(fields))
    }

    /// The add-ons for names `host` runs, split as `addOns(_:mayWork:preferences:)` does,
    /// a paid one asked whether it may work with `licence`: one whose licence cannot be
    /// checked may not, as in the overview (ADR 0071); none when the host cannot be reached.
    @MainActor
    public static func addOns(
        from host: some AddOnHosting, licence: LicenceContext, preferences: AddOnPreferences
    ) async -> (on: [AddOnFields], off: [AddOnFields]) {
        let all = (try? await host.availableModules()) ?? []
        var mayWork: [String: Bool] = [:]
        for module in all where !module.isFree {
            do {
                let state = try await host.licenceState(moduleID: module.id, licence: licence)
                mayWork[module.id] = state?.mayWork ?? true
            } catch {
                mayWork[module.id] = false
            }
        }
        return addOns(all, mayWork: { mayWork[$0] ?? true }, preferences: preferences)
    }

    @MainActor
    private static func fields(_ addOn: AddOnDescription) -> AddOnFields {
        (NameReviewText.name(of: addOn), addOn.names.fields)
    }
}
