import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Builds what a module receives about an item the user chose (ADR 0057). This is
/// where a path stops: the request holds names and data, never where the item is.
public struct NameRequestBuilder: Sendable {
    /// The most sibling names in a request, enough to recognize a pattern.
    public static let maximumSiblings = 1000
    /// The type reported when the file's own cannot be read.
    private static let unknownContentType = "public.data"

    private let extractor: ContentExtractor
    private let dateReader: FileDateReader

    /// Creates a builder.
    public init(
        extractor: ContentExtractor = ContentExtractor(),
        dateReader: FileDateReader = FileDateReader()
    ) {
        self.extractor = extractor
        self.dateReader = dateReader
    }

    /// Returns the request for an item: its name, facts and the names beside it, never its
    /// contents (ADR 0059).
    ///
    /// - Parameters:
    ///   - item: An item the user chose.
    ///   - siblings: The items of its folder. Hidden items and the item itself are left out.
    ///   - id: An id that means nothing outside this request.
    public func request(
        for item: FileItem, siblings: [FileItem], id: String = UUID().uuidString
    ) -> NameRequest {
        let url = URL(fileURLWithPath: item.id.rawValue)
        let values = try? url.resourceValues(forKeys: [.contentTypeKey, .creationDateKey])
        return NameRequest(
            id: id, name: item.name,
            contentType: values?.contentType?.identifier ?? Self.unknownContentType,
            byteCount: item.size, created: values?.creationDate, modified: item.modified,
            suggestedDate: item.kind == .file
                ? dateReader.suggestedDate(of: url, isOnlyOnline: item.isOnlyOnline) : nil,
            siblingNames: Array(
                siblings.lazy.filter { $0.id != item.id && !$0.isHidden }.map(\.name)
                    .prefix(Self.maximumSiblings)))
    }

    /// Returns the request for a file's contents, with no name (ADR 0059); nil for an item
    /// that is no file on this device, as a folder or a file that is only online, which
    /// reading would start downloading.
    ///
    /// - Parameters:
    ///   - item: An item the user chose.
    ///   - neededContent: What the module declared.
    ///   - pages: How many first pages of a PDF it declared (ADR 0061).
    ///   - id: An id that means nothing outside this request.
    public func contentRequest(
        for item: FileItem, neededContent: Set<ModuleContentKind>, pages: Int = 1,
        id: String = UUID().uuidString
    ) -> ContentRequest? {
        guard item.kind == .file, !item.isOnlyOnline else { return nil }
        let url = URL(fileURLWithPath: item.id.rawValue)
        let values = try? url.resourceValues(forKeys: [.contentTypeKey, .creationDateKey])
        return ContentRequest(
            id: id, contentType: values?.contentType?.identifier ?? Self.unknownContentType,
            byteCount: item.size, created: values?.creationDate, modified: item.modified,
            content: extractor.content(of: url, kinds: neededContent, pages: pages))
    }
}
