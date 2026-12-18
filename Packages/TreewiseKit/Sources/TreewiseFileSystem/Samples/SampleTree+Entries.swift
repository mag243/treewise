import Foundation

/// The tree's folders and files, as the App Store's screenshots show them (ADR 0118): the
/// documents of a household, a few photos and two work files.
extension SampleTree {
    private static let hour: TimeInterval = 3600
    private static let day: TimeInterval = 24 * hour
    private static let kilobyte = 1000
    private static let megabyte = 1000 * kilobyte

    /// The top folder of the household's documents.
    public static let documents = Name(en: "Documents", nl: "Documenten", de: "Dokumente")
    /// The top folder of the photos.
    public static let photos = Name(en: "Photos", nl: "Foto’s", de: "Fotos")
    /// The top folder of the work files.
    public static let work = Name(en: "Work", nl: "Werk", de: "Arbeit")
    /// The documents' folder of earlier years.
    public static let archive = Name(en: "Archive", nl: "Archief", de: "Archiv")
    /// The documents' folder of invoices, which the samples fill.
    public static let invoices = Name(en: "Invoices", nl: "Facturen", de: "Rechnungen")
    /// The documents' folder of recipes, empty.
    public static let recipes = Name(en: "Recipes", nl: "Recepten", de: "Rezepte")
    /// The documents' folder of travel papers, empty.
    public static let travel = Name(en: "Travel", nl: "Reizen", de: "Reisen")
    static let budget = Name(
        en: "Budget 2026.xlsx", nl: "Begroting 2026.xlsx", de: "Budget 2026.xlsx")
    static let lighthouse = Name(en: "Lighthouse.jpg", nl: "Vuurtoren.jpg", de: "Leuchtturm.jpg")

    /// The tree's top folders, in the order a sidebar shows them.
    public static let tops = [documents, photos, work]

    /// The guide beside the top folders, and every folder and file below them.
    public static let entries: [Entry] =
        [guideEntry] + documentEntries + otherEntries + summerPhotos + bills + financeEntries

    private static let documentEntries: [Entry] = [
        .folder(documents, archive, age: 9 * day),
        .file(documents, archive, budget, age: 40 * day, bytes: 41 * kilobyte),
        .file(
            documents, archive,
            Name(
                en: "Tax return 2025.pdf", nl: "Belastingaangifte 2025.pdf",
                de: "Steuererklärung 2025.pdf"),
            age: 60 * day, bytes: 820 * kilobyte),
        .folder(documents, invoices, age: 3 * day),
        .folder(documents, recipes, age: 21 * day),
        .folder(documents, travel, age: 1 * day + 5 * hour),
        .file(documents, budget, age: 2 * hour, bytes: 48 * kilobyte),
        .file(
            documents,
            Name(
                en: "Meeting notes.docx", nl: "Notulen overleg.docx",
                de: "Besprechungsnotizen.docx"),
            age: 26 * hour, bytes: 112 * kilobyte),
        .file(
            documents, Name(en: "Garden plan.pdf", nl: "Tuinplan.pdf", de: "Gartenplan.pdf"),
            age: 5 * day, bytes: 2_300 * kilobyte),
        .file(documents, lighthouse, age: 6 * day, bytes: 0),
        .file(
            documents,
            Name(en: "Moving checklist.txt", nl: "Verhuislijst.txt", de: "Umzugsliste.txt"),
            age: 12 * day, bytes: 3 * kilobyte),
        .file(
            documents,
            Name(en: "Presentation.key", nl: "Presentatie.key", de: "Präsentation.key"),
            age: 33 * day, bytes: 14 * megabyte),
        .file(
            documents, Name(en: "Reading list.md", nl: "Leeslijst.md", de: "Leseliste.md"),
            age: 45 * day, bytes: 2 * kilobyte),
        .file(
            documents, Name(en: "Birthdays.txt", nl: "Verjaardagen.txt", de: "Geburtstage.txt"),
            age: 90 * day, bytes: 1 * kilobyte),
        .file(
            documents,
            Name(
                en: "Car insurance.pdf", nl: "Autoverzekering.pdf", de: "Autoversicherung.pdf"),
            age: 120 * day, bytes: 310 * kilobyte),
        .file(
            documents, Name(en: "Floor plan.pdf", nl: "Plattegrond.pdf", de: "Grundriss.pdf"),
            age: 17 * day, bytes: 1_200 * kilobyte),
        .file(
            documents,
            Name(
                en: "Holiday budget.xlsx", nl: "Vakantiebudget.xlsx", de: "Urlaubsbudget.xlsx"),
            age: 3 * hour, bytes: 26 * kilobyte),
        .file(
            documents,
            Name(
                en: "Letter to the landlord.docx", nl: "Brief aan de verhuurder.docx",
                de: "Brief an den Vermieter.docx"),
            age: 2 * day, bytes: 38 * kilobyte),
        .file(
            documents, Name(en: "Packing list.md", nl: "Paklijst.md", de: "Packliste.md"),
            age: 4 * day, bytes: 1 * kilobyte),
        .file(
            documents,
            Name(
                en: "Wedding speech.docx", nl: "Speech bruiloft.docx", de: "Hochzeitsrede.docx"),
            age: 50 * day, bytes: 64 * kilobyte),
    ]

    private static let otherEntries: [Entry] = [
        .folder(photos, summer, age: 70 * day),
        .file(
            photos, Name(en: "Beach.jpg", nl: "Strand.jpg", de: "Strand.jpg"), age: 72 * day,
            bytes: 0),
        .file(
            photos, Name(en: "Dunes.jpg", nl: "Duinen.jpg", de: "Dünen.jpg"), age: 72 * day,
            bytes: 0),
        .file(
            work,
            Name(
                en: "Quarterly report.pdf", nl: "Kwartaalrapport.pdf", de: "Quartalsbericht.pdf"),
            age: 4 * day, bytes: 1_600 * kilobyte),
        .file(
            work, Name(en: "Roadmap.numbers", nl: "Planning.numbers", de: "Planung.numbers"),
            age: 8 * day, bytes: 380 * kilobyte),
    ]
}
