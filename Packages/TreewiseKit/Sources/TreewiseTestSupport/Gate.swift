/// Holds work at a point a test chooses, until the test lets it go on.
public actor Gate {
    private var isClosed = false
    private var held: [CheckedContinuation<Void, Never>] = []

    /// Creates an open gate.
    public init() {}

    /// How much work it holds.
    public var holding: Int { held.count }

    /// Holds all that comes from now on.
    public func close() { isClosed = true }

    /// Lets go of what it holds, and holds nothing more.
    public func open() {
        isClosed = false
        for waiting in held { waiting.resume() }
        held = []
    }

    /// Goes on at once while the gate is open, and else once it opens.
    public func pass() async {
        guard isClosed else { return }
        await withCheckedContinuation { held.append($0) }
    }

    /// Returns once the gate holds something.
    public func untilHolding() async {
        while held.isEmpty { await Task.yield() }
    }
}
