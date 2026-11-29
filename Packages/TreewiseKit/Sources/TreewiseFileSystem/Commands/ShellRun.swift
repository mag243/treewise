#if os(macOS)
    import Foundation
    import Synchronization

    /// Runs a script in the user's shell, as a login shell and interactive, without input,
    /// and returns what it wrote; nil when it failed, could not start or did not end with its
    /// output within `timeout`, in which case it is stopped (ADR 0155).
    struct ShellRun: Sendable {
        /// What a run waits for: the shell's end and the end of its output.
        private struct Progress {
            var written = Data()
            var status: Int32?
            var outputEnded = false
            var answered = false
        }

        /// The progress, shared by the handlers.
        private final class Shared: Sendable {
            let progress = Mutex(Progress())
        }

        private typealias Answer = @Sendable (_ giveUp: Bool) -> Void

        let shell: String
        let timeout: Duration

        func output(of script: String) async -> String? {
            let process = Process()
            process.executableURL = URL(filePath: shell)
            process.arguments = ["-l", "-i", "-c", script]
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let pipe = Pipe()
            process.standardOutput = pipe
            let progress = Shared()
            return await withCheckedContinuation { continuation in
                let answer = Self.answering(continuation, progress)
                Self.watch(process, pipe, progress, answer)
                do {
                    try process.run()
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    answer(true)
                    return
                }
                Task.detached { [timeout] in
                    try? await Task.sleep(for: timeout)
                    if process.isRunning { process.terminate() }
                    pipe.fileHandleForReading.readabilityHandler = nil
                    answer(true)
                }
            }
        }

        /// Answers once: with the output when the shell and its output ended and it
        /// succeeded; with nothing when it is given up on first.
        private static func answering(
            _ continuation: CheckedContinuation<String?, Never>, _ shared: Shared
        ) -> Answer {
            { giveUp in
                let output: String?? = shared.progress.withLock { state in
                    guard !state.answered else { return .none }
                    let done = state.status != nil && state.outputEnded
                    guard done || giveUp else { return .none }
                    state.answered = true
                    guard done, state.status == 0 else { return .some(nil) }
                    return .some(String(bytes: state.written, encoding: .utf8))
                }
                if let output { continuation.resume(returning: output) }
            }
        }

        /// Collects what the shell writes as it comes, and notes when it and its output end.
        private static func watch(
            _ process: Process, _ pipe: Pipe, _ shared: Shared,
            _ answer: @escaping Answer
        ) {
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let part = handle.availableData
                if part.isEmpty {
                    handle.readabilityHandler = nil
                    shared.progress.withLock { $0.outputEnded = true }
                    answer(false)
                } else {
                    shared.progress.withLock { $0.written.append(part) }
                }
            }
            process.terminationHandler = { finished in
                shared.progress.withLock { $0.status = finished.terminationStatus }
                answer(false)
            }
        }
    }
#endif
