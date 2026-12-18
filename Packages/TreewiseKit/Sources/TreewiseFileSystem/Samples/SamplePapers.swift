import CoreGraphics
import Foundation

/// The pages of the samples' PDFs (ADR 0178): an overview, an invoice, a report with a
/// chart and a slide, each with the line that it is a sample at its foot.
extension SampleDocuments {
    /// Where a page's text starts and ends, its sizes of letters, and how far its foot's
    /// note is from the paper's end.
    static let margin = 72.0
    static let titleSize = 26.0
    static let headingSize = 14.0
    static let textSize = 12.0
    static let smallSize = 9.0
    static let rowHeight = 26.0
    private static let titleLine = 104.0
    private static let ruleLine = 120.0
    /// Where a page's own content starts, below its title.
    static let top = 160.0
    /// The space above a step of the guide, and between its heading and its text.
    private static let stepGap = 10.0
    private static let headingGap = 20.0
    /// The guide's list of folders: how far a level stands in, where the counts stand, and
    /// the height of a line.
    private static let depthIndent = 22.0
    private static let countColumn = 400.0
    private static let listHeight = 24.0
    private static let footRule = 62.0
    private static let footLine = 46.0
    private static let centsInWhole = 100
    /// The part of an amount with VAT that is VAT, 21 in 121.
    private static let taxPart = 21
    private static let withTax = 121

    func words(_ name: SampleTree.Name) -> String { name.text(in: language) }

    /// The pages of `entry`: one, but for the guide, which lists the folders on a second.
    func pages(for entry: SampleTree.Entry, key: String, title: String) -> [SamplePage] {
        let first = page(for: entry, key: key, title: title)
        return entry.path.count == 1 ? [first, contents()] : [first]
    }

    /// The page of `entry`, by what its file is.
    func page(for entry: SampleTree.Entry, key: String, title: String) -> SamplePage {
        if entry.path.count == 1 { return guide(title: title) }
        if entry.isForSamplesOnly { return invoice(entry, title: title) }
        switch key {
        case "Garden plan": return gardenPlan(title: title)
        case "Floor plan": return floorPlan(title: title)
        case "Quarterly report": return report(title: title)
        case "Presentation": return slide(title: title)
        default:
            guard let statement = SampleTree.statements[key] else { return titled(title) }
            return overview(statement, title: title)
        }
    }

    /// A page with `title` as its heading over a rule, and the note at its foot.
    func titled(
        _ title: String, size: CGSize = SamplePage.upright,
        color: SamplePage.Color = .ink
    ) -> SamplePage {
        var page = SamplePage(size: size)
        page.text(
            title, x: Self.margin, y: Self.titleLine, size: Self.titleSize, font: .bold,
            color: color)
        page.line(
            from: CGPoint(x: Self.margin, y: Self.ruleLine),
            to: CGPoint(x: size.width - Self.margin, y: Self.ruleLine), .accent, width: 1.5)
        foot(&page)
        return page
    }

    /// The line that the file is a sample, small, above the paper's end.
    private func foot(_ page: inout SamplePage) {
        let width = page.size.width - 2 * Self.margin
        page.line(
            from: CGPoint(x: Self.margin, y: page.size.height - Self.footRule),
            to: CGPoint(x: page.size.width - Self.margin, y: page.size.height - Self.footRule),
            .rule, width: 0.5)
        _ = page.paragraph(
            words(Self.note), x: Self.margin, y: page.size.height - Self.footLine, width: width,
            size: Self.smallSize, color: .grey)
    }

    /// An amount of cents as the language writes it.
    func money(_ cents: Int) -> String {
        let part = cents % Self.centsInWhole
        let number =
            "\(cents / Self.centsInWhole)\(language == "en" ? "." : ",")\(part < 10 ? "0" : "")"
            + "\(part)"
        return language == "de" ? "\(number) €" : "€ \(number)"
    }

    // MARK: - An overview

    private func overview(_ statement: SampleTree.Statement, title: String) -> SamplePage {
        var page = titled(title)
        let width = page.size.width - 2 * Self.margin
        page.text(
            words(statement.heading), x: Self.margin, y: Self.top, size: Self.headingSize,
            font: .bold, color: .accent)
        var line = Self.top + 2 * Self.rowHeight
        for (index, row) in statement.rows.enumerated() {
            if index.isMultiple(of: 2) {
                page.fill(
                    CGRect(x: Self.margin - 8, y: line - 17, width: width + 16, height: 26),
                    .band)
            }
            page.text(words(row.label), x: Self.margin, y: line, size: Self.textSize, color: .grey)
            page.text(words(row.value), x: 300, y: line, size: Self.textSize, font: .bold)
            line += Self.rowHeight
        }
        return page
    }

    // MARK: - The guide

    /// The guide: what the samples are, and each step under its heading.
    private func guide(title: String) -> SamplePage {
        var page = titled(title)
        let width = page.size.width - 2 * Self.margin
        var line = page.paragraph(
            words(SampleTree.guideLead), x: Self.margin, y: Self.top, width: width,
            size: Self.textSize, color: .grey)
        for (index, step) in SampleTree.guideSteps.enumerated() {
            line += Self.stepGap
            page.text(
                "\(index + 1)  \(words(step.heading))", x: Self.margin, y: line,
                size: Self.headingSize, font: .bold, color: .accent)
            line = page.paragraph(
                words(step.text), x: Self.margin, y: line + Self.headingGap, width: width,
                size: Self.textSize)
        }
        return page
    }

    /// The guide's second page: every folder of the samples, deeper ones further in, each
    /// with how many files it holds.
    private func contents() -> SamplePage {
        var page = titled(words(SampleTree.guideContents))
        var line = Self.top
        for folder in SampleTree.folders(in: language) {
            let x = Self.margin + Double(folder.path.count - 1) * Self.depthIndent
            page.text(
                folder.path[folder.path.count - 1], x: x, y: line, size: Self.textSize,
                font: folder.path.count == 1 ? .bold : .regular)
            page.text(
                words(SampleTree.count(ofFiles: folder.files)), x: Self.countColumn, y: line,
                size: Self.textSize, color: .grey)
            line += Self.listHeight
        }
        return page
    }

    // MARK: - An invoice

    /// An invoice under its sender's name: the day it was written, what was delivered, the
    /// VAT in it and what it comes to. In a sender's own folder the sender is the folder's
    /// name, as a scan's name says nothing.
    private func invoice(_ entry: SampleTree.Entry, title: String) -> SamplePage {
        let folder = entry.path.dropLast().last.map(words) ?? ""
        let sender =
            folder == words(SampleTree.invoices)
            ? String(title.drop { $0.isNumber || $0 == "-" || $0 == " " }) : folder
        let day = (entry.captured ?? "").prefix { $0 != " " }.replacingOccurrences(
            of: ":", with: "-")
        let whole = Self.leastAmount + Self.seed(of: title) % Self.amountSpread
        let total = whole * Self.centsInWhole + Self.centsInWhole / 2
        let tax = total * Self.taxPart / Self.withTax
        var page = titled(sender, color: .accent)
        page.text(
            "\(words(SampleTree.invoice)) \(title)", x: Self.margin, y: Self.top,
            size: Self.headingSize, font: .bold)
        page.text(
            "\(words(SampleTree.date)): \(day)", x: Self.margin, y: Self.top + Self.rowHeight,
            size: Self.textSize, color: .grey)
        let rows = [
            (words(SampleTree.goods), money(total - tax), SamplePage.Font.regular),
            (words(SampleTree.tax), money(tax), .regular),
            (words(SampleTree.total), money(total), .bold),
        ]
        var line = Self.top + 3 * Self.rowHeight + 8
        let width = page.size.width - 2 * Self.margin
        page.fill(CGRect(x: Self.margin - 8, y: line - 17, width: width + 16, height: 26), .band)
        page.text(
            words(SampleTree.description), x: Self.margin, y: line, size: Self.textSize,
            font: .bold)
        page.text(words(SampleTree.amount), x: 400, y: line, size: Self.textSize, font: .bold)
        for (label, amount, font) in rows {
            line += Self.rowHeight
            page.text(label, x: Self.margin, y: line, size: Self.textSize, font: font)
            page.text(amount, x: 400, y: line, size: Self.textSize, font: font)
        }
        page.line(
            from: CGPoint(x: Self.margin - 8, y: line - 18),
            to: CGPoint(x: Self.margin + width + 8, y: line - 18), .ink, width: 0.8)
        page.text(
            words(SampleTree.payment), x: Self.margin, y: line + 2 * Self.rowHeight,
            size: Self.textSize, color: .grey)
        return page
    }

    // MARK: - A report

    /// A summary, a chart of the revenue by quarter, and an outlook.
    private func report(title: String) -> SamplePage {
        var page = titled(title)
        let width = page.size.width - 2 * Self.margin
        let summary = SampleTree.reportSummary.map(words).joined(separator: " ")
        var line = page.paragraph(
            summary, x: Self.margin, y: Self.top, width: width, size: Self.textSize)
        line += Self.rowHeight
        page.text(
            words(SampleTree.reportChart), x: Self.margin, y: line, size: Self.headingSize,
            font: .bold, color: .accent)
        let foot = line + 270
        for (index, thousands) in SampleTree.revenue.enumerated() {
            let left = Self.margin + 40 + Double(index) * 100
            let height = Double(thousands) * 3.5
            page.fill(CGRect(x: left, y: foot - height, width: 60, height: height), .accent)
            page.centered(
                "\(thousands)", x: left + 30, y: foot - height - 8, size: Self.textSize,
                font: .bold)
            page.centered(
                "\(words(SampleTree.quarter))\(index + 1)", x: left + 30, y: foot + 18,
                size: Self.textSize, color: .grey)
        }
        page.line(
            from: CGPoint(x: Self.margin, y: foot), to: CGPoint(x: Self.margin + width, y: foot),
            .ink, width: 1)
        _ = page.paragraph(
            words(SampleTree.reportOutlook), x: Self.margin, y: foot + 60, width: width,
            size: Self.textSize)
        return page
    }

    // MARK: - A slide

    /// A slide on its side: the title on a band of color, and three points.
    private func slide(title: String) -> SamplePage {
        var page = SamplePage(size: SamplePage.slide)
        page.fill(CGRect(x: 0, y: 0, width: page.size.width, height: 210), .accent)
        page.text(title, x: Self.margin, y: 130, size: 44, font: .bold, color: .white)
        page.text(
            words(SampleTree.slideSubtitle), x: Self.margin, y: 170, size: 20, color: .white)
        for (index, point) in SampleTree.slidePoints.enumerated() {
            let line = 290 + Double(index) * 62
            page.disc(center: CGPoint(x: Self.margin + 8, y: line - 8), radius: 7, .accent)
            page.text(words(point), x: Self.margin + 34, y: line, size: 24)
        }
        foot(&page)
        return page
    }
}
