import Foundation

/// The labels of the samples' two drawn plans (ADR 0178), a garden and a flat.
extension SampleTree {
    // MARK: - The garden

    static let lawn = Name(en: "Lawn", nl: "Gazon", de: "Rasen")
    static let terrace = Name(en: "Terrace", nl: "Terras", de: "Terrasse")
    static let house = Name(en: "House", nl: "Huis", de: "Haus")
    static let border = Name(en: "Border", nl: "Border", de: "Staudenbeet")
    static let beds = Name(en: "Vegetable beds", nl: "Moestuinbakken", de: "Gemüsebeete")
    static let pond = Name(en: "Pond", nl: "Vijver", de: "Teich")
    static let shed = Name(en: "Shed", nl: "Schuur", de: "Schuppen")
    static let tree = Name(en: "Apple tree", nl: "Appelboom", de: "Apfelbaum")
    static let plants = Name(en: "Plants", nl: "Planten", de: "Pflanzen")
    static let plantList = [
        Name(
            en: "Border: lavender, sage and catmint", nl: "Border: lavendel, salie en kattenkruid",
            de: "Staudenbeet: Lavendel, Salbei und Katzenminze"),
        Name(
            en: "Vegetable beds: tomatoes, beans and lettuce",
            nl: "Moestuinbakken: tomaten, bonen en sla",
            de: "Gemüsebeete: Tomaten, Bohnen und Salat"),
        Name(
            en: "Apple tree: planted in 2024", nl: "Appelboom: geplant in 2024",
            de: "Apfelbaum: gepflanzt 2024"),
        Name(
            en: "North is at the top of the plan.", nl: "Het noorden is boven op de plattegrond.",
            de: "Norden ist auf dem Plan oben."),
    ]

    // MARK: - The flat

    /// A room of the flat: its name, and its place and size in metres from the flat's top
    /// left.
    struct Room {
        let name: Name
        let x: Double
        let y: Double
        let width: Double
        let depth: Double
    }

    static let rooms = [
        Room(
            name: Name(en: "Living room", nl: "Woonkamer", de: "Wohnzimmer"), x: 0, y: 0,
            width: 5, depth: 4.2),
        Room(
            name: Name(en: "Kitchen", nl: "Keuken", de: "Küche"), x: 5, y: 0, width: 4, depth: 3),
        Room(name: Name(en: "Hall", nl: "Hal", de: "Flur"), x: 5, y: 3, width: 4, depth: 1.2),
        Room(
            name: Name(en: "Bedroom", nl: "Slaapkamer", de: "Schlafzimmer"), x: 0, y: 4.2,
            width: 5.6, depth: 2.4),
        Room(
            name: Name(en: "Bathroom", nl: "Badkamer", de: "Bad"), x: 5.6, y: 4.2, width: 3.4,
            depth: 2.4),
    ]
    static let floorArea = Name(
        en: "Total floor area: 59 m²", nl: "Totale vloeroppervlakte: 59 m²",
        de: "Gesamte Wohnfläche: 59 m²")
    static let ceiling = Name(
        en: "Ceiling height: 2.6 m", nl: "Plafondhoogte: 2,6 m", de: "Deckenhöhe: 2,6 m")
}
