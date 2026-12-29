import Foundation

/// The undo and redo steps of one undo manager, one after another: each starts work that goes
/// on after ⌘Z returns, and a second ⌘Z needs what the first leaves (ADR 0018).
@MainActor
final class UndoQueue {
    private static let queues = NSMapTable<UndoManager, UndoQueue>.weakToStrongObjects()

    private var last: Task<Void, Never>?

    /// The queue of `undoManager`, which all windows with that manager share.
    static func of(_ undoManager: UndoManager) -> UndoQueue {
        if let queue = queues.object(forKey: undoManager) { return queue }
        let queue = UndoQueue()
        queues.setObject(queue, forKey: undoManager)
        return queue
    }

    /// Runs `step` once every step before it has ended.
    @discardableResult
    func run<Value: Sendable>(_ step: @escaping @MainActor () async -> Value) -> Task<Value, Never>
    {
        let earlier = last
        let task = Task { @MainActor in
            await earlier?.value
            return await step()
        }
        last = Task { _ = await task.value }
        return task
    }
}
