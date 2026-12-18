import Foundation

/// The files to try the names on (ADR 0145, ADR 0178): photos and invoices whose names
/// follow a pattern, with a few that do not, so a proposal is found at once.
extension SampleTree {
    private static let day: TimeInterval = 24 * 3600

    /// The photos' folder of one summer, whose names follow a pattern.
    public static let summer = Name(en: "Summer 2026", nl: "Zomer 2026", de: "Sommer 2026")
    /// The photo named by the camera, which Rename with Suggestions names after the others.
    public static let cameraPhoto = Name(
        en: "IMG_4127.jpg", nl: "IMG_4127.jpg", de: "IMG_4127.jpg")

    /// Three photos named by the day they were taken and the place, the least a pattern is
    /// recognized from, and the camera's, in the summer's folder: the place is the same in
    /// each, so the suggestion is a whole name.
    static let summerPhotos: [Entry] = [
        .photo(
            photos, summer,
            Name(
                en: "2026-07-12 Cornwall.jpg", nl: "2026-07-12 Texel.jpg",
                de: "2026-07-12 Sylt.jpg"),
            age: 131 * day, captured: "2026:07:12 10:42:00"),
        .photo(
            photos, summer,
            Name(
                en: "2026-07-13 Cornwall.jpg", nl: "2026-07-13 Texel.jpg",
                de: "2026-07-13 Sylt.jpg"),
            age: 130 * day, captured: "2026:07:13 17:05:00"),
        .photo(
            photos, summer,
            Name(
                en: "2026-07-14 Cornwall.jpg", nl: "2026-07-14 Texel.jpg",
                de: "2026-07-14 Sylt.jpg"),
            age: 129 * day, captured: "2026:07:14 09:18:00"),
        .photo(photos, summer, cameraPhoto, age: 128 * day, captured: "2026:07:15 19:36:00"),
    ]

    /// The invoices' folder of one sender, whose invoices are named after it.
    public static let energy = Name(
        en: "Greenfield Energy", nl: "Groenveld Energie", de: "Grünfeld Energie")

    /// Invoices named by the day they were written and their sender, and one named by its
    /// sender alone, which Suggest Names gives the date written in it. The samples alone
    /// hold them; the senders are invented.
    static let bills: [Entry] =
        [
            .invoice(
                documents, invoices,
                Name(
                    en: "2026-02-03 Harbour Garage.pdf", nl: "2026-02-03 Garage De Haven.pdf",
                    de: "2026-02-03 Werkstatt am Hafen.pdf"),
                age: 314 * day, written: "2026:02:03 09:00:00"),
            .invoice(
                documents, invoices,
                Name(
                    en: "2026-03-12 Northbrook Water.pdf",
                    nl: "2026-03-12 Waterbedrijf Noorderbeek.pdf",
                    de: "2026-03-12 Wasserwerk Nordbach.pdf"),
                age: 277 * day, written: "2026:03:12 09:00:00"),
            .invoice(
                documents, invoices,
                Name(
                    en: "2026-04-21 Sunrise Bakery.pdf", nl: "2026-04-21 Bakkerij Zonsopgang.pdf",
                    de: "2026-04-21 Bäckerei Sonnenaufgang.pdf"),
                age: 237 * day, written: "2026:04:21 09:00:00"),
            .invoice(
                documents, invoices,
                Name(
                    en: "Harbour Garage.pdf", nl: "Garage De Haven.pdf",
                    de: "Werkstatt am Hafen.pdf"),
                age: 195 * day, written: "2026:06:02 09:00:00"),
        ] + energyBills

    /// One sender's folder: three invoices named by the day they were written and the
    /// folder's own name, and two scans, which Suggest Names gives a whole name from the
    /// date written in them and the folder.
    private static let energyBills: [Entry] =
        [.samplesFolder(documents, invoices, energy, age: 12 * day)]
        + [("01:08", 340.0), ("02:09", 308), ("03:09", 280)].map { written, age in
            let date = written.replacingOccurrences(of: ":", with: "-")
            return .invoice(
                documents, invoices, energy,
                Name(
                    en: "2026-\(date) Greenfield Energy.pdf",
                    nl: "2026-\(date) Groenveld Energie.pdf",
                    de: "2026-\(date) Grünfeld Energie.pdf"),
                age: age * day, written: "2026:\(written) 09:00:00")
        }
        + [("0412", "04:08", 250.0), ("0413", "05:08", 220)].map { number, written, age in
            let name = "Scan \(number).pdf"
            return .invoice(
                documents, invoices, energy, Name(en: name, nl: name, de: name),
                age: age * day, written: "2026:\(written) 09:00:00")
        }
}
