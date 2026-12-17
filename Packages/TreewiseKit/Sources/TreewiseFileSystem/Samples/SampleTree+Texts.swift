import Foundation

/// What the samples' letters, notes and lists say (ADR 0178), by the English name of their
/// file without its kind: paragraphs or list items, each of one or more sentences. All of
/// it is invented.
extension SampleTree {
    /// The texts whose lines are the items of a list.
    static let lists: Set<String> = [
        "Moving checklist", "Birthdays", "Reading list", "Packing list",
    ]

    static let texts: [String: [[Name]]] = [
        "Meeting notes": meetingNotes,
        "Letter to the landlord": letter,
        "Wedding speech": speech,
        "Moving checklist": movingChecklist,
        "Birthdays": birthdays,
        "Reading list": readingList,
        "Packing list": packingList,
    ]

    private static let meetingNotes: [[Name]] = [
        [
            Name(
                en: "Present: Anna, Ben, Carla and David.",
                nl: "Aanwezig: Anna, Ben, Carla en David.",
                de: "Anwesend: Anna, Ben, Carla und David.")
        ],
        [
            Name(
                en: "1. The spring planning is on schedule.",
                nl: "1. De voorjaarsplanning ligt op schema.",
                de: "1. Die Frühjahrsplanung liegt im Zeitplan."),
            Name(
                en: "Ben shares the timetable before Friday.",
                nl: "Ben deelt het rooster vóór vrijdag.",
                de: "Ben teilt den Plan bis Freitag."),
        ],
        [
            Name(
                en: "2. The new supplier delivers from April.",
                nl: "2. De nieuwe leverancier levert vanaf april.",
                de: "2. Der neue Lieferant liefert ab April."),
            Name(
                en: "Carla checks the first order.",
                nl: "Carla controleert de eerste bestelling.",
                de: "Carla prüft die erste Bestellung."),
        ],
        [
            Name(
                en: "3. The summer outing is on 20 June.",
                nl: "3. Het zomeruitje is op 20 juni.",
                de: "3. Der Sommerausflug ist am 20. Juni."),
            Name(
                en: "David collects ideas.", nl: "David verzamelt ideeën.",
                de: "David sammelt Ideen."),
        ],
        [
            Name(
                en: "Next meeting: the first Tuesday of next month.",
                nl: "Volgend overleg: de eerste dinsdag van volgende maand.",
                de: "Nächste Besprechung: am ersten Dienstag des nächsten Monats.")
        ],
    ]

    private static let letter: [[Name]] = [
        [
            Name(
                en: "Dear Mr Hartley,", nl: "Geachte heer Van Dalen,",
                de: "Sehr geehrter Herr Hartmann,")
        ],
        [
            Name(
                en: "Since last week the tap in the kitchen has been dripping,",
                nl: "Sinds vorige week druppelt de kraan in de keuken,",
                de: "seit letzter Woche tropft der Wasserhahn in der Küche,"),
            Name(
                en: "and the window in the bedroom no longer closes well.",
                nl: "en het raam in de slaapkamer sluit niet meer goed.",
                de: "und das Fenster im Schlafzimmer schließt nicht mehr richtig."),
            Name(
                en: "Could you send someone to look at both?",
                nl: "Kunt u iemand sturen om naar beide te kijken?",
                de: "Könnten Sie jemanden schicken, der sich beides ansieht?"),
        ],
        [
            Name(
                en: "I am at home on weekdays after five, and all day on Saturdays.",
                nl: "Ik ben op werkdagen na vijf uur thuis, en op zaterdag de hele dag.",
                de: "Ich bin werktags nach 17 Uhr zu Hause und samstags den ganzen Tag.")
        ],
        [Name(en: "Kind regards,", nl: "Met vriendelijke groet,", de: "Mit freundlichen Grüßen")],
        [Name(en: "Sam Rivers", nl: "Sam de Rivier", de: "Sam Fluss")],
    ]

    private static let speech: [[Name]] = [
        [
            Name(
                en: "Dear Emma and Noah,", nl: "Lieve Emma en Noah,", de: "Liebe Emma, lieber Noah,"
            )
        ],
        [
            Name(
                en: "When Emma first told me about Noah,",
                nl: "Toen Emma me voor het eerst over Noah vertelde,",
                de: "als Emma mir zum ersten Mal von Noah erzählte,"),
            Name(
                en: "she talked for an hour and forgot her tea. That is how I knew.",
                nl: "praatte ze een uur lang en vergat ze haar thee. Toen wist ik het.",
                de: "redete sie eine Stunde lang und vergaß ihren Tee. Da wusste ich es."),
        ],
        [
            Name(
                en: "You make each other laugh, you make each other better,",
                nl: "Jullie maken elkaar aan het lachen, jullie maken elkaar beter,",
                de: "Ihr bringt einander zum Lachen, ihr macht einander besser,"),
            Name(
                en: "and you both make a very good lasagne.",
                nl: "en samen maken jullie een heel goede lasagne.",
                de: "und zusammen macht ihr eine sehr gute Lasagne."),
        ],
        [
            Name(
                en: "May your home always be full of friends, music and good food.",
                nl: "Moge jullie huis altijd vol vrienden, muziek en lekker eten zijn.",
                de: "Möge euer Zuhause immer voller Freunde, Musik und gutem Essen sein.")
        ],
        [Name(en: "To Emma and Noah!", nl: "Op Emma en Noah!", de: "Auf Emma und Noah!")],
    ]

    private static let movingChecklist: [[Name]] = [
        [
            Name(
                en: "Give notice on the old flat", nl: "Huur van de oude woning opzeggen",
                de: "Alte Wohnung kündigen")
        ],
        [Name(en: "Book the removal van", nl: "Verhuisbus reserveren", de: "Umzugswagen buchen")],
        [
            Name(
                en: "Collect boxes and tape", nl: "Dozen en tape verzamelen",
                de: "Kartons und Klebeband besorgen")
        ],
        [
            Name(
                en: "Report the new address to the council",
                nl: "Nieuwe adres doorgeven aan de gemeente",
                de: "Neue Adresse beim Einwohnermeldeamt melden")
        ],
        [
            Name(
                en: "Move the internet connection", nl: "Internet laten verhuizen",
                de: "Internetanschluss ummelden")
        ],
        [
            Name(
                en: "Read the meters on moving day",
                nl: "Meterstanden opnemen op de verhuisdag",
                de: "Zählerstände am Umzugstag ablesen")
        ],
        [
            Name(
                en: "Hand in the old keys", nl: "Oude sleutels inleveren",
                de: "Alte Schlüssel abgeben")
        ],
    ]

    private static let birthdays: [[Name]] = [
        [
            Name(
                en: "14 January: Grandma Rose", nl: "14 januari: oma Roos",
                de: "14. Januar: Oma Rosa")
        ],
        [Name(en: "3 March: Noah", nl: "3 maart: Noah", de: "3. März: Noah")],
        [Name(en: "22 May: Emma", nl: "22 mei: Emma", de: "22. Mai: Emma")],
        [Name(en: "9 July: Uncle Peter", nl: "9 juli: oom Peter", de: "9. Juli: Onkel Peter")],
        [Name(en: "30 September: Lily", nl: "30 september: Lily", de: "30. September: Lily")],
        [Name(en: "17 December: Dad", nl: "17 december: papa", de: "17. Dezember: Papa")],
    ]

    private static let readingList: [[Name]] = [
        [
            Name(
                en: "The Lighthouse Keeper's Garden", nl: "De tuin van de vuurtorenwachter",
                de: "Der Garten des Leuchtturmwärters")
        ],
        [
            Name(
                en: "A Short History of Bridges", nl: "Een korte geschiedenis van bruggen",
                de: "Eine kurze Geschichte der Brücken")
        ],
        [
            Name(
                en: "Bread, Salt and Patience", nl: "Brood, zout en geduld",
                de: "Brot, Salz und Geduld")
        ],
        [
            Name(
                en: "The Night Train to the Coast", nl: "De nachttrein naar de kust",
                de: "Der Nachtzug zur Küste")
        ],
        [
            Name(
                en: "How Birds Find Their Way", nl: "Hoe vogels de weg vinden",
                de: "Wie Vögel ihren Weg finden")
        ],
        [
            Name(
                en: "Letters from a Small Island", nl: "Brieven van een klein eiland",
                de: "Briefe von einer kleinen Insel")
        ],
    ]

    private static let packingList: [[Name]] = [
        [
            Name(
                en: "Passport and tickets", nl: "Paspoort en tickets",
                de: "Reisepass und Tickets")
        ],
        [Name(en: "Phone charger", nl: "Telefoonoplader", de: "Ladegerät")],
        [Name(en: "Rain jacket", nl: "Regenjas", de: "Regenjacke")],
        [Name(en: "Walking shoes", nl: "Wandelschoenen", de: "Wanderschuhe")],
        [
            Name(
                en: "Swimwear and towel", nl: "Zwemkleding en handdoek",
                de: "Badesachen und Handtuch")
        ],
        [Name(en: "Sunscreen", nl: "Zonnebrandcrème", de: "Sonnencreme")],
        [
            Name(
                en: "A book for the train", nl: "Een boek voor in de trein",
                de: "Ein Buch für die Zugfahrt")
        ],
    ]
}
