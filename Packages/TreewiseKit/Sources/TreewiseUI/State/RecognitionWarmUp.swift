import TreewiseCore
import TreewiseModuleInterface

/// Loads the model that recognizes a logo's text once, when an add-on that reads logos, for
/// names or for filing, is on and may work, so the first logo read does not wait for it (ADR 0163). The app asks
/// when it starts, when the add-ons are turned on or off, and when the overview opens;
/// only the first time it is due does it warm.
@MainActor
public final class RecognitionWarmUp {
    private let warm: @Sendable () -> Void
    private var isWarmed = false

    /// A warm-up that calls `warm`, which must return at once and load the model away
    /// from the main actor: loading can take many seconds.
    public init(warm: @escaping @Sendable () -> Void) {
        self.warm = warm
    }

    /// Warms, the first time an add-on that reads the pictures' text is on and may work.
    public func warmIfDue(
        host: some AddOnHosting, licence: LicenceContext, preferences: AddOnPreferences
    ) async {
        guard !isWarmed else { return }
        let (on, _) = await AddOnsInUse.split(
            from: host, licence: licence, preferences: preferences)
        let namesReadLogos = on.contains { $0.names.neededContent.contains(.pictureText) }
        let filingReadsLogos = await filingReadsLogos(
            host: host, licence: licence, preferences: preferences)
        let readsLogos = namesReadLogos || filingReadsLogos
        // Another call may have warmed while this one asked the host.
        guard !isWarmed, readsLogos else { return }
        isWarmed = true
        warm()
    }

    /// Whether an add-on for filing that reads a sender's logo is on and may work, as it
    /// reads logos while it learns (ADR 0189).
    private func filingReadsLogos(
        host: some AddOnHosting, licence: LicenceContext, preferences: AddOnPreferences
    ) async -> Bool {
        let all = (try? await host.availableModules()) ?? []
        for module in all
        where module.filing?.neededContent.contains(.pictureText) == true
            && preferences.isOn(module.id)
        {
            do {
                let state = try await host.licenceState(moduleID: module.id, licence: licence)
                if state?.mayWork ?? true { return true }
            } catch {
                continue
            }
        }
        return false
    }
}
