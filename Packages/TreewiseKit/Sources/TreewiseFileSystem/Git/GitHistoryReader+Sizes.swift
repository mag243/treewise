#if os(macOS)
    import Foundation
    import TreewiseCore

    extension GitHistoryReader {
        /// `diff` with the sizes of each binary file before and after (ADR 0153): those
        /// of its objects in the commits `before` and `after`, as `git ls-tree` lists them
        /// once for each, or, for `after` `nil`, the file on disk. A size that cannot be
        /// read stays unknown.
        func withSizes(
            _ diff: GitDiff, before: String?, after: String?, paths: [String],
            in repository: GitRepository
        ) async -> GitDiff {
            guard diff.files.contains(where: \.isBinary) else { return diff }
            let old = await sizes(in: before, paths: paths, repository: repository)
            let new = await sizes(in: after, paths: paths, repository: repository)
            let top = URL(filePath: repository.top.rawValue, directoryHint: .isDirectory)
            var files = diff.files
            for index in files.indices where files[index].isBinary {
                let file = files[index]
                files[index].oldSize = file.oldObject.flatMap { old[$0] }
                files[index].newSize =
                    after == nil
                    ? Self.sizeOnDisk(of: file, in: top) : file.newObject.flatMap { new[$0] }
            }
            return GitDiff(files: files, isComplete: diff.isComplete)
        }

        /// The size of each file's object under `paths` in `commit`, by object.
        private func sizes(in commit: String?, paths: [String], repository: GitRepository)
            async -> [String: Int64]
        {
            guard let tool, let commit else { return [:] }
            let arguments =
                Self.global + ["ls-tree", "-r", "-l", "-z", "--full-tree", commit, "--"]
                + paths.map(Self.pathspec)
            guard
                let output = try? await GitProcess.run(
                    tool, in: repository.top.rawValue, arguments)
            else { return [:] }
            return Self.sizes(listed: output)
        }

        /// Reads `<mode> <type> <object> <size>\t<path>` records ended by NUL.
        private static func sizes(listed output: Data) -> [String: Int64] {
            var sizes: [String: Int64] = [:]
            for record in output.split(separator: 0) {
                guard let tab = record.firstIndex(of: UInt8(ascii: "\t")) else { continue }
                // swiftlint:disable:next optional_data_string_conversion - mode, type, object and size are ASCII
                let fields = String(decoding: record[..<tab], as: UTF8.self)
                    .split(separator: " ", omittingEmptySubsequences: true)
                guard fields.count == 4, let size = Int64(fields[3]) else { continue }
                sizes[String(fields[2])] = size
            }
            return sizes
        }

        private static func sizeOnDisk(of file: GitFileDiff, in top: URL) -> Int64? {
            guard file.change != .deleted else { return nil }
            let url = top.appending(path: file.path, directoryHint: .notDirectory)
            let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            return size.map(Int64.init)
        }
    }
#endif
