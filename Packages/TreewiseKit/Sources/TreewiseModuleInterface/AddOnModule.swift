import TreewiseCore

/// What every add-on is, whatever it does: its description and its licence (ADR 0057,
/// ADR 0071). It gets no way to reach a file, and on the Mac it runs in a service without
/// access to the network or the user's files.
///
/// This interface is internal to Treewise: it has no stability promise, and the official app
/// loads no third-party add-ons (ADR 0055).
public protocol AddOnModule: Sendable {
    /// A stable id.
    var id: String { get }
    /// What this add-on is, for the app to show and to know without running it.
    var description: AddOnDescription { get }
    /// What its licence lets it do, or nil when it needs no licence (ADR 0071).
    func licenceState(licence: LicenceContext) -> ModuleLicenceState?
}

extension AddOnModule {
    /// The id, from the description.
    public var id: String { description.id }

    /// An add-on needs no licence unless it says so.
    public func licenceState(licence: LicenceContext) -> ModuleLicenceState? {
        nil
    }
}

/// An add-on for folder structures (ADR 0091, ADR 0099, ADR 0160): Treewise recognizes the
/// fields of a template and makes the folders itself, and offers the bar, a template for new
/// folders and the name settings taken along while this add-on's licence lets it work. It
/// is asked only for its description and licence state.
public protocol FolderStructureModule: AddOnModule {}
