import Foundation

/// The samples' guide (ADR 0178): one page beside the top folders that says what to try
/// and where, by the names of the samples' own folders and of the app's commands.
extension SampleTree {
    /// A step of the guide: what it is about, and what to do.
    struct Step {
        let heading: Name
        let text: Name
    }

    /// The guide's file, beside the top folders.
    public static let guide = Name(
        en: "Start here.pdf", nl: "Begin hier.pdf", de: "Hier starten.pdf")

    /// How long before the making the guide was written: a moment, so it is the newest.
    private static let guideAge: TimeInterval = 60

    static let guideEntry = Entry(
        path: [guide], isFolder: false, age: guideAge, bytes: 0, isForSamplesOnly: true)

    static let guideLead = Name(
        en: "These folders hold made-up documents and photos to try Treewise with. "
            + "Nothing here is real, so change whatever you like.",
        nl: "Deze mappen bevatten verzonnen documenten en foto’s om Treewise mee te proberen. "
            + "Niets hier is echt, dus verander wat je wilt.",
        de: "Diese Ordner enthalten erfundene Dokumente und Fotos, um Treewise auszuprobieren. "
            + "Nichts hier ist echt, also ändere, was du möchtest.")

    /// A way down the samples as the guide writes it: the names in the language, with a
    /// mark between them that the page's letters hold.
    private static func way(_ names: Name...) -> Name {
        Name(
            en: names.map(\.en).joined(separator: " > "),
            nl: names.map(\.nl).joined(separator: " > "),
            de: names.map(\.de).joined(separator: " > "))
    }

    static let guideSteps: [Step] = [
        Step(
            heading: Name(en: "Look around", nl: "Kijk rond", de: "Sieh dich um"),
            text: Name(
                en: "Tap a folder to open it and a file to look at it. "
                    + "The path above the list leads back up.",
                nl: "Tik op een map om die te openen en op een bestand om het te bekijken. "
                    + "Het pad boven de lijst brengt je terug omhoog.",
                de: "Tippe auf einen Ordner, um ihn zu öffnen, und auf eine Datei, um sie "
                    + "anzusehen. Der Pfad über der Liste führt wieder nach oben.")),
        Step(
            heading: Name(
                en: "Copy, move and rename", nl: "Kopieer, verplaats en wijzig namen",
                de: "Kopieren, bewegen und umbenennen"),
            text: Name(
                en: "Touch and hold a file or folder for Copy, Move to…, Rename and more, "
                    + "or drag a file onto a folder. Undo takes every change back.",
                nl: "Houd een bestand of map vast voor Kopieer, Verplaats naar…, Wijzig naam "
                    + "en meer, of sleep een bestand naar een map. Herstel maakt elke "
                    + "wijziging ongedaan.",
                de: "Halte eine Datei oder einen Ordner gedrückt für Kopieren, Bewegen nach…, "
                    + "Umbenennen und mehr, oder ziehe eine Datei auf einen Ordner. "
                    + "Widerrufen nimmt jede Änderung zurück.")),
        photoStep, folderStep, templateStep, yearsStep,
        Step(
            heading: Name(
                en: "Your own files", nl: "Je eigen bestanden", de: "Deine eigenen Dateien"),
            text: Name(
                en: "Add Location in the sidebar adds your own folders, such as iCloud Drive "
                    + "or a folder on this device. Remove the samples whenever you like; Settings adds "
                    + "them again.",
                nl: "Voeg locatie toe in de navigatiekolom voegt je eigen mappen toe, zoals "
                    + "iCloud Drive of een map op dit apparaat. Verwijder de voorbeelden wanneer je "
                    + "wilt; Instellingen voegt ze opnieuw toe.",
                de: "Ort hinzufügen in der Seitenleiste fügt deine eigenen Ordner hinzu, wie "
                    + "iCloud Drive oder einen Ordner auf diesem Gerät. Entferne die Beispiele jederzeit; "
                    + "die Einstellungen fügen sie wieder hinzu.")),
    ]

    private static let photoStep: Step = {
        let folder = way(photos, summer)
        return Step(
            heading: Name(
                en: "A name for a photo", nl: "Een naam voor een foto", de: "Ein Name für ein Foto"),
            text: Name(
                en: "Open \(folder.en), touch and hold \(cameraPhoto.en) and choose Rename "
                    + "with Suggestions…. Treewise proposes a name like the other photos "
                    + "have, with the day this one was taken.",
                nl: "Open \(folder.nl), houd \(cameraPhoto.nl) vast en kies Wijzig naam met "
                    + "voorstellen…. Treewise stelt een naam voor zoals de andere foto’s "
                    + "hebben, met de dag waarop deze is genomen.",
                de: "Öffne \(folder.de), halte \(cameraPhoto.de) gedrückt und wähle Mit "
                    + "Vorschlägen umbenennen …. Treewise schlägt einen Namen vor, wie ihn "
                    + "die anderen Fotos haben, mit dem Tag der Aufnahme."))
    }()

    private static let folderStep: Step = {
        let folder = way(documents, invoices, energy)
        return Step(
            heading: Name(
                en: "Names for a whole folder", nl: "Namen voor een hele map",
                de: "Namen für einen ganzen Ordner"),
            text: Name(
                en: "Open \(folder.en) and choose Suggest Names for Whole Folder… from the "
                    + "View menu at the top. Treewise names the two scans by the day "
                    + "each was made and the folder’s name.",
                nl: "Open \(folder.nl) en kies Stel namen voor de hele map voor… in het "
                    + "menu Weergave bovenaan. Treewise noemt de twee scans naar de dag "
                    + "waarop elk is gemaakt en de naam van de map.",
                de: "Öffne \(folder.de) und wähle Namen für ganzen Ordner vorschlagen … im "
                    + "Menü Darstellung oben. Treewise benennt die zwei Scans nach dem "
                    + "Tag, an dem jeder erstellt wurde, und dem Namen des Ordners."))
    }()

    private static let templateStep = Step(
        heading: Name(
            en: "A folder structure to use again", nl: "Een mapstructuur om opnieuw te gebruiken",
            de: "Eine Ordnerstruktur zum Wiederverwenden"),
        text: Name(
            en: "Touch and hold \(documents.en) and choose Folder Structure, then Save as "
                + "Template…. New Folders from Template makes the same folders in another "
                + "folder.",
            nl: "Houd \(documents.nl) vast en kies Mapstructuur en dan Bewaar als sjabloon…. "
                + "Nieuwe mappen uit sjabloon maakt dezelfde mappen in een andere map.",
            de: "Halte \(documents.de) gedrückt und wähle Ordnerstruktur, dann Als Vorlage "
                + "sichern …. Neue Ordner aus Vorlage erstellt dieselben Ordner in einem "
                + "anderen Ordner."))

    private static let yearsStep: Step = {
        let last = years[years.count - 1]
        let folder = way(finances, last)
        return Step(
            heading: Name(
                en: "One folder renamed in every year", nl: "Eén map hernoemd in elk jaar",
                de: "Ein Ordner in jedem Jahr umbenannt"),
            text: Name(
                en: "Open \(folder.en), touch and hold \(yearsTax.en) and choose Rename in "
                    + "All Years…. Treewise renames the folder in every year beside it too.",
                nl: "Open \(folder.nl), houd \(yearsTax.nl) vast en kies Wijzig naam in alle "
                    + "jaren…. Treewise wijzigt de naam ook in elk jaar ernaast.",
                de: "Öffne \(folder.de), halte \(yearsTax.de) gedrückt und wähle In allen "
                    + "Jahren umbenennen …. Treewise benennt den Ordner auch in jedem Jahr "
                    + "daneben um."))
    }()

    /// The heading of the guide's second page.
    static let guideContents = Name(
        en: "What is in the samples", nl: "Wat er in de voorbeelden zit",
        de: "Was die Beispiele enthalten")

    /// How many files a folder holds, as the guide's second page says it.
    static func count(ofFiles count: Int) -> Name {
        switch count {
        case 0: Name(en: "empty", nl: "leeg", de: "leer")
        case 1: Name(en: "1 file", nl: "1 bestand", de: "1 Datei")
        default: Name(en: "\(count) files", nl: "\(count) bestanden", de: "\(count) Dateien")
        }
    }

    /// Every folder of the samples by its path in `language`, a folder before the folders
    /// in it and folders side by side by name, each with the number of files right in it.
    static func folders(in language: String) -> [(path: [String], files: Int)] {
        let paths = { (entry: Entry) in entry.path.map { $0.text(in: language) } }
        let folders = tops.map { [$0.text(in: language)] } + entries.filter(\.isFolder).map(paths)
        let files = entries.filter { !$0.isFolder }.map { Array(paths($0).dropLast()) }
        return folders.sorted { $0.lexicographicallyPrecedes($1) }.map { folder in
            (folder, files.count { $0 == folder })
        }
    }
}
