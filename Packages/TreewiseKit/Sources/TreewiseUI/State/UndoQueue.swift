import Foundation
import Observation

/// The undo and redo steps of one undo manager, one after another: each starts work that goes
/// on after ⌘Z returns, and a second ⌘Z needs what the first leaves (ADR 0018).
@MainActor
@Observable
final class UndoQueue {
    @ObservationIgnored private static let queues = NSMapTable<UndoManager, UndoQueue>
        .weakToStrongObjects()

    @ObservationIgnored private var last: Task<Void, Never>?
    /// How many steps were registered so far, by undoing and redoing too.
    fileprivate private(set) var count = 0

    /// The queue of `undoManager`, which all windows with that manager share.
    static func of(_ undoManager: UndoManager) -> UndoQueue {
        if let queue = queues.object(forKey: undoManager) { return queue }
        let queue = UndoQueue()
        queues.setObject(queue, forKey: undoManager)
        return queue
    }

    /// Counts a step just registered with `undoManager`, and returns how to tell it later.
    @discardableResult
    static func note(stepOf undoManager: UndoManager) -> UndoMark {
        let queue = of(undoManager)
        queue.count += 1
        return UndoMark(queue: queue, number: queue.count, undoManager: undoManager)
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

/// One step of the history that all windows share, for a button that takes back that step
/// and no other (ADR 0215).
@MainActor
public struct UndoMark {
    fileprivate let queue: UndoQueue
    fileprivate let number: Int
    fileprivate weak var undoManager: UndoManager?

    /// Whether Undo takes back this step: nothing was done, undone or redone after it.
    public var isNext: Bool { queue.count == number }

    /// Undoes this step; does nothing when another one is next.
    public func undo() {
        guard isNext, let undoManager, undoManager.canUndo else { return }
        undoManager.undo()
    }
}
