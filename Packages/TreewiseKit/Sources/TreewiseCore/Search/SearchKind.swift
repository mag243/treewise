import Foundation

/// A kind of item a search can ask for (ADR 0202), told by the extension of its name.
public enum SearchKind: String, Sendable, CaseIterable {
    case folder, pdf, document, spreadsheet, image, video, audio

    /// The extensions of each kind of file, in lower case.
    private static let extensions: [SearchKind: Set<String>] = [
        .pdf: ["pdf"],
        .document: [
            "doc", "docx", "dot", "dotx", "epub", "key", "markdown", "md", "odp", "odt", "pages",
            "ppt", "pptx", "rtf", "rtfd", "tex", "txt",
        ],
        .spreadsheet: ["csv", "numbers", "ods", "tsv", "xls", "xlsm", "xlsx"],
        .image: [
            "arw", "avif", "bmp", "cr2", "cr3", "dng", "eps", "gif", "heic", "heif", "ico",
            "jpeg", "jpg", "nef", "png", "psd", "raf", "raw", "svg", "tif", "tiff", "webp",
        ],
        .video: ["3gp", "avi", "m4v", "mkv", "mov", "mp4", "mpeg", "mpg", "mts", "webm", "wmv"],
        .audio: [
            "aac", "aif", "aiff", "caf", "flac", "m4a", "mid", "midi", "mp3", "ogg", "opus", "wav",
            "wma",
        ],
    ]

    /// Whether `item` is of this kind.
    func matches(_ item: FileItem) -> Bool {
        if item.isContainer { return self == .folder }
        let ending = (item.name as NSString).pathExtension.lowercased()
        return Self.extensions[self]?.contains(ending) ?? false
    }
}
