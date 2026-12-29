#if os(macOS)
    import Foundation

    /// Access lists that forbid deleting, as macOS puts on Movies and Desktop.
    enum ItemProtection {
        static func protect(_ item: URL) throws { try chmod("+a", "everyone deny delete", item) }

        static func protectEntries(of folder: URL) throws {
            try chmod("+a", "everyone deny delete_child", folder)
        }

        /// Takes the lists off everything in `folder`, so that it can go.
        static func clear(_ folder: URL) { try? chmod("-R", "-N", folder) }

        private static func chmod(_ change: String, _ rule: String, _ file: URL) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/chmod")
            process.arguments = [change, rule, file.path]
            try process.run()
            process.waitUntilExit()
        }
    }
#endif
