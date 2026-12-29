#if os(macOS)
    import Foundation
    import TreewiseCore
    import TreewiseTestSupport

    /// What the tests share that need a second volume: a disk image, with a Trash of its own.
    protocol DiskImageTesting {}

    extension DiskImageTesting {
        /// Runs `body` with a fresh disk image of 50 MB mounted at `<directory>/Volume`, and
        /// detaches it afterwards, also when `body` fails.
        func withVolume(
            in directory: TempDirectory, _ body: (URL) async throws -> Void
        ) async throws {
            let image = directory.url("Volume.dmg").path
            let mountPoint = directory.url("Volume")
            try Self.hdiutil(
                "create", "-size", "50m", "-fs", "APFS", "-volname", "TreewiseTest", image)
            try Self.hdiutil("attach", image, "-nobrowse", "-mountpoint", mountPoint.path)
            defer { try? Self.hdiutil("detach", mountPoint.path, "-force") }
            try await body(mountPoint)
        }

        static func hdiutil(_ arguments: String...) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            process.arguments = arguments + ["-quiet"]
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw FileSystemError.notWritable(FileItem.ID(arguments.joined(separator: " ")))
            }
        }
    }
#endif
