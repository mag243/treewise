import Foundation

/// Keeping the list between two runs of the app (ADR 0218).
extension FolderCatalog {
    /// How long a walk goes on before what it read is kept again.
    static let keepsEvery: TimeInterval = 60

    /// Takes up what was kept, once; a question that comes meanwhile waits for it.
    func takeUp() async {
        if takingUp == nil {
            takingUp = Task { [weak self, keeper] in
                guard let record = await keeper?.read() else { return }
                await self?.adopt(record)
            }
        }
        await takingUp?.value
    }

    private func adopt(_ record: CatalogRecord) {
        guard record.root == root else { return }
        known.adopt(record.folders)
        endedAt = endedAt ?? record.endedAt
        hasStarted = hasStarted || record.hasStarted
        lastKept = now()
    }

    /// Keeps the list now, when it changed since it was kept, as when the app leaves the
    /// front.
    public func keep() async {
        guard let keeper, hasNews, !isKeeping else { return }
        isKeeping = true
        hasNews = false
        lastKept = now()
        await keeper.write(
            CatalogRecord(
                root: root, folders: known.folders, hasStarted: hasStarted, endedAt: endedAt))
        isKeeping = false
    }

    /// Keeps the list when a walk ended, or went on for `keepsEvery`.
    func keepIfDue() {
        hasNews = true
        guard keeper != nil, !isWalking || now().timeIntervalSince(lastKept) >= Self.keepsEvery
        else { return }
        Task { await keep() }
    }
}
