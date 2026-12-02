import Foundation

/// Content extracted from an item. A field is nil when the module did not declare
/// it or when it could not be extracted (ADR 0057).
public struct ModuleContent: Hashable, Sendable, Codable {
    /// The item's text, in reading order.
    public let text: String?
    /// The item's text with its position on each page.
    public let positionedText: [PositionedText]?
    /// PNG images of the item's pages.
    public let pageImages: [Data]?
    /// Whether its text was recognized from a picture, as of a scan, and not read: a module
    /// may leave such text alone (ADR 0159).
    public let isRecognized: Bool

    /// Whether it holds nothing at all.
    public var isEmpty: Bool { text == nil && positionedText == nil && pageImages == nil }

    /// Creates content.
    public init(
        text: String? = nil, positionedText: [PositionedText]? = nil, pageImages: [Data]? = nil,
        isRecognized: Bool = false
    ) {
        self.text = text
        self.positionedText = positionedText
        self.pageImages = pageImages
        self.isRecognized = isRecognized
    }

    private enum CodingKeys: String, CodingKey {
        case text, positionedText, pageImages, isRecognized
    }

    /// Decodes content; content written without `isRecognized` holds read text.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        positionedText = try container.decodeIfPresent(
            [PositionedText].self, forKey: .positionedText)
        pageImages = try container.decodeIfPresent([Data].self, forKey: .pageImages)
        isRecognized = try container.decodeIfPresent(Bool.self, forKey: .isRecognized) ?? false
    }
}

/// A piece of text and where it stands on a page.
public struct PositionedText: Hashable, Sendable, Codable {
    /// The text.
    public let text: String
    /// The page's index, from 0.
    public let page: Int
    /// The left edge, as a fraction of the page's width from its left.
    public let x: Double
    /// The top edge, as a fraction of the page's height from its top.
    public let y: Double
    /// The width, as a fraction of the page's width.
    public let width: Double
    /// The height, as a fraction of the page's height.
    public let height: Double

    /// Creates a positioned text.
    public init(text: String, page: Int, x: Double, y: Double, width: Double, height: Double) {
        self.text = text
        self.page = page
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
