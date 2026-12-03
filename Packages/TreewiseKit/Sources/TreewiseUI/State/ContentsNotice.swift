import TreewiseCore
import TreewiseModuleInterface

/// The notice that an add-on reads the text of documents, shown once on each Mac (ADR
/// 0161): when the overview opens with such an add-on on, or when it starts to work in
/// Settings. Keep On leaves it on; Turn Off turns it off everywhere, as its switch in
/// Settings does, and its licence or trial stays.
public struct ContentsNotice: Hashable, Sendable {
    /// The add-on that reads contents.
    public let addOn: AddOnDescription
    /// The add-ons for names the app has, which turning one off is weighed against.
    let catalog: [String]

    /// The notice to show, or nil when it was shown on this Mac or no add-on that reads
    /// contents is on and may work.
    @MainActor
    public static func due(
        host: some AddOnHosting, licence: LicenceContext, settings: BrowserSettings
    ) async -> ContentsNotice? {
        guard !settings.showedContentsNotice else { return nil }
        let (on, off) = await AddOnsInUse.split(
            from: host, licence: licence, preferences: settings.addOns)
        guard let reader = on.first(where: { !$0.names.neededContent.isEmpty }) else {
            return nil
        }
        let catalog = ((try? await host.availableModules()) ?? on + off)
            .filter(\.proposesNames).map(\.id)
        return ContentsNotice(addOn: reader, catalog: catalog)
    }

    /// The user keeps the add-on on.
    @MainActor
    public func keepOn(settings: BrowserSettings) {
        settings.showedContentsNotice = true
    }

    /// The user turns the add-on off everywhere.
    @MainActor
    public func turnOff(settings: BrowserSettings) {
        settings.showedContentsNotice = true
        settings.addOns.setOn(addOn.id, on: false, catalog: catalog)
    }
}
