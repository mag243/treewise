/// Where a document may belong.
public struct SmartFilingAdvice: Hashable, Sendable, Codable {
    /// How sure the add-on is of the places.
    public let sureness: SmartFilingSureness
    /// The places, the best first; empty when it knows none.
    public let places: [SmartFilingPlace]
    /// Who sent the document, as it names them, nil when it was not read.
    public let sender: String?

    /// Creates advice.
    public init(sureness: SmartFilingSureness, places: [SmartFilingPlace], sender: String?) {
        self.sureness = sureness
        self.places = places
        self.sender = sender
    }

    /// The advice with no more places than a host takes, so an add-on cannot flood a menu.
    public var limited: SmartFilingAdvice {
        SmartFilingAdvice(
            sureness: sureness, places: Array(places.prefix(AddOnLimits.maximumPlaces)),
            sender: sender)
    }
}
