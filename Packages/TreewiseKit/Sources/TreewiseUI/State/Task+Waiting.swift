/// Waiting a moment at most for a task, so a window opens with what is there by then.
extension Task where Failure == Never {
    /// What the task gives when it is done within `limit`, else nil; it goes on then.
    public func value(within limit: Duration) async -> Success? {
        let (values, continuation) = AsyncStream.makeStream(of: Success.self)
        let waiting = Task<Void, Never> {
            continuation.yield(await self.value)
            continuation.finish()
        }
        let timer = Task<Void, Never> {
            // Ended early only when the value was there first.
            try? await Task<Never, Never>.sleep(for: limit)
            continuation.finish()
        }
        defer {
            waiting.cancel()
            timer.cancel()
        }
        return await values.first { _ in true }
    }
}
