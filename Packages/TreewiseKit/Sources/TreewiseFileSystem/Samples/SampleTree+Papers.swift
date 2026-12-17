import Foundation

/// What the samples' PDFs say (ADR 0178): the rows of an overview, a report, a slide, and
/// the labels of an invoice and of the two plans. All of it is invented.
extension SampleTree {
    /// An overview: what it is, and its rows of a label and a value.
    struct Statement {
        let heading: Name
        let rows: [(label: Name, value: Name)]
    }

    private static func same(_ text: String) -> Name { Name(en: text, nl: text, de: text) }

    static let statements: [String: Statement] = [
        "Car insurance": Statement(
            heading: Name(
                en: "Policy overview", nl: "Polisoverzicht", de: "Versicherungsübersicht"),
            rows: [
                (
                    Name(en: "Policy number", nl: "Polisnummer", de: "Versicherungsnummer"),
                    same("CI-2026-0417")
                ),
                (
                    Name(en: "Insured", nl: "Verzekerde", de: "Versicherungsnehmer"),
                    Name(en: "Sam Rivers", nl: "Sam de Rivier", de: "Sam Fluss")
                ),
                (
                    Name(en: "Vehicle", nl: "Voertuig", de: "Fahrzeug"),
                    Name(
                        en: "Compact hatchback, built 2021", nl: "Hatchback, bouwjaar 2021",
                        de: "Kompaktwagen, Baujahr 2021")
                ),
                (
                    Name(en: "Cover", nl: "Dekking", de: "Deckung"),
                    Name(
                        en: "Third party, fire and theft", nl: "WA beperkt casco",
                        de: "Haftpflicht und Teilkasko")
                ),
                (
                    Name(en: "Excess", nl: "Eigen risico", de: "Selbstbeteiligung"),
                    Name(en: "€ 250", nl: "€ 250", de: "250 €")
                ),
                (
                    Name(en: "Premium per year", nl: "Premie per jaar", de: "Jahresbeitrag"),
                    Name(en: "€ 486.00", nl: "€ 486,00", de: "486,00 €")
                ),
            ]),
        "Tax return 2025": Statement(
            heading: Name(
                en: "Summary of the return", nl: "Samenvatting van de aangifte",
                de: "Zusammenfassung der Erklärung"),
            rows: [
                (Name(en: "Tax year", nl: "Belastingjaar", de: "Steuerjahr"), same("2025")),
                (
                    Name(
                        en: "Income from work", nl: "Inkomen uit werk", de: "Einkünfte aus Arbeit"),
                    Name(en: "€ 41,200", nl: "€ 41.200", de: "41.200 €")
                ),
                (
                    Name(en: "Deductions", nl: "Aftrekposten", de: "Abzüge"),
                    Name(en: "€ 3,150", nl: "€ 3.150", de: "3.150 €")
                ),
                (
                    Name(
                        en: "Taxable income", nl: "Belastbaar inkomen",
                        de: "Zu versteuerndes Einkommen"),
                    Name(en: "€ 38,050", nl: "€ 38.050", de: "38.050 €")
                ),
                (
                    Name(en: "Tax withheld", nl: "Ingehouden belasting", de: "Einbehaltene Steuer"),
                    Name(en: "€ 9,480", nl: "€ 9.480", de: "9.480 €")
                ),
                (
                    Name(en: "Refund", nl: "Teruggaaf", de: "Erstattung"),
                    Name(en: "€ 312", nl: "€ 312", de: "312 €")
                ),
            ]),
    ]

    // MARK: - The report

    /// The report's revenue by quarter, in thousands.
    static let revenue = [42, 48, 55, 63]
    static let quarter = Name(en: "Q", nl: "K", de: "Q")
    static let reportSummary = [
        Name(
            en: "Revenue grew in every quarter of 2026,",
            nl: "De omzet groeide in elk kwartaal van 2026,",
            de: "Der Umsatz wuchs in jedem Quartal 2026,"),
        Name(
            en: "and the fourth quarter was the best of the year.",
            nl: "en het vierde kwartaal was het beste van het jaar.",
            de: "und das vierte Quartal war das beste des Jahres."),
        Name(
            en: "Costs stayed within the budget.", nl: "De kosten bleven binnen de begroting.",
            de: "Die Kosten blieben im Budget."),
    ]
    static let reportChart = Name(
        en: "Revenue per quarter, in thousands of euros",
        nl: "Omzet per kwartaal, in duizenden euro’s", de: "Umsatz pro Quartal, in Tausend Euro")
    static let reportOutlook = Name(
        en: "Outlook: two new customers start in the first quarter of 2027.",
        nl: "Vooruitblik: in het eerste kwartaal van 2027 beginnen twee nieuwe klanten.",
        de: "Ausblick: Im ersten Quartal 2027 beginnen zwei neue Kunden.")

    // MARK: - The slide

    static let slideSubtitle = Name(
        en: "Plans for the new year", nl: "Plannen voor het nieuwe jaar",
        de: "Pläne für das neue Jahr")
    static let slidePoints = [
        Name(
            en: "A new website before the summer", nl: "Een nieuwe website vóór de zomer",
            de: "Eine neue Website vor dem Sommer"),
        Name(
            en: "Twice as many newsletter readers",
            nl: "Twee keer zoveel lezers van de nieuwsbrief",
            de: "Doppelt so viele Leser des Newsletters"),
        Name(
            en: "One open day for the neighbourhood", nl: "Eén open dag voor de buurt",
            de: "Ein Tag der offenen Tür für die Nachbarschaft"),
    ]

    // MARK: - An invoice

    static let invoice = Name(en: "Invoice", nl: "Factuur", de: "Rechnung")
    static let date = Name(en: "Date", nl: "Datum", de: "Datum")
    static let description = Name(en: "Description", nl: "Omschrijving", de: "Beschreibung")
    static let amount = Name(en: "Amount", nl: "Bedrag", de: "Betrag")
    static let goods = Name(
        en: "Goods and services", nl: "Goederen en diensten", de: "Waren und Leistungen")
    static let tax = Name(en: "VAT", nl: "Btw", de: "MwSt.")
    static let total = Name(en: "Total", nl: "Totaal", de: "Summe")
    static let payment = Name(
        en: "Please pay within 14 days. Thank you.",
        nl: "Graag betalen binnen 14 dagen. Dank u wel.",
        de: "Bitte zahlen Sie innerhalb von 14 Tagen. Vielen Dank.")
}
