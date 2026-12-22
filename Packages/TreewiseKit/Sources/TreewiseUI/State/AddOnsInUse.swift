import TreewiseCore
import TreewiseModuleInterface

/// The add-ons for names that are on and those that are off, across the app (ADR 0159): an
/// add-on is off when it may not work, as without a licence, or the user turned it off in
/// Settings; one that an add-on that is on replaces is neither, as its fields are that
/// one's too. One that is off replaces nothing.
public enum AddOnsInUse {
    /// The add-ons for names among `all`, split.
    public static func split(
        _ all: [AddOnDescription], mayWork: (String) -> Bool, preferences: AddOnPreferences
    ) -> (on: [AddOnDescription], off: [AddOnDescription]) {
        let names = all.filter(\.proposesNames)
        // One turned off replaces nothing, so turning it off loses what the one it
        // replaces does (ADR 0161).
        let on = AddOnDescription.offered(
            names.filter { mayWork($0.id) && preferences.isOn($0.id) })
        let onIDs = Set(on.map(\.id))
        let replaced = Set(on.flatMap(\.names.replaces))
        let off = names.filter { !onIDs.contains($0.id) && !replaced.contains($0.id) }
        return (on, off)
    }

    /// The add-ons for names Settings shows a card for, in `all`'s order: each but one that
    /// an add-on that is on and may work replaces (ADR 0067), so one turned off shows
    /// beside the one it replaces, with its switch (ADR 0161).
    public static func cards(
        _ all: [AddOnDescription], mayWork: (String) -> Bool, preferences: AddOnPreferences
    ) -> [AddOnDescription] {
        let names = all.filter(\.proposesNames)
        let replaced = Set(
            names.filter { mayWork($0.id) && preferences.isOn($0.id) }.flatMap(\.names.replaces))
        return names.filter { !replaced.contains($0.id) }
    }

    /// The ids of the add-ons for names that are on and may work, one an add-on replaces
    /// included, in `all`'s order: those that propose names once one is turned off, which
    /// decide whether a card is the last that works (ADR 0070, ADR 0161).
    public static func working(
        _ all: [AddOnDescription], mayWork: (String) -> Bool, preferences: AddOnPreferences
    ) -> [String] {
        let names = all.filter(\.proposesNames).map(\.id)
        return names.filter { preferences.isOn($0) && mayWork($0) }
    }

    /// The add-ons for names `host` runs, split, a paid one asked whether it may work with
    /// `licence`: one whose licence cannot be checked may not, as in the overview (ADR
    /// 0071); none when the host cannot be reached.
    public static func split(
        from host: some AddOnHosting, licence: LicenceContext, preferences: AddOnPreferences
    ) async -> (on: [AddOnDescription], off: [AddOnDescription]) {
        let all = (try? await host.availableModules()) ?? []
        var mayWork: [String: Bool] = [:]
        for module in all where !module.isFree {
            mayWork[module.id] = await Self.mayWork(module.id, on: host, licence: licence)
        }
        return split(all, mayWork: { mayWork[$0] ?? true }, preferences: preferences)
    }

    /// The add-on for filing `host` runs, where it is on by `isOn` and may work with
    /// `licence`; nil where there is none, or it is off or may not work (ADR 0185).
    @MainActor static func smartFiling(
        from host: some AddOnHosting, licence: LicenceContext,
        isOn: @MainActor (String) -> Bool
    ) async -> AddOnDescription? {
        guard let all = try? await host.availableModules(),
            let found = all.first(where: { $0.smartFiling != nil }), isOn(found.id)
        else { return nil }
        return await mayWork(found.id, on: host, licence: licence) ? found : nil
    }

    /// Whether the add-on `id` that `host` runs may work with `licence`: one without a
    /// licence state needs none, and one whose licence cannot be checked may not (ADR 0071).
    private static func mayWork(
        _ id: String, on host: some AddOnHosting, licence: LicenceContext
    ) async -> Bool {
        do {
            return try await host.licenceState(moduleID: id, licence: licence)?.mayWork ?? true
        } catch {
            return false
        }
    }
}
