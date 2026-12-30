import Foundation
import Observation
import SwiftData

@Observable
@MainActor
public final class SyncQueueManager {
    public private(set) var pendingCount: Int = 0
    public private(set) var isSyncing: Bool = false
    public private(set) var lastSyncedAt: Date?
    public private(set) var lastSyncNote: String = "Local store ready"

    private let apiClient: TakalAPIClientProtocol

    public init(apiClient: TakalAPIClientProtocol) {
        self.apiClient = apiClient
    }

    public func refreshPendingCount(in context: ModelContext) {
        let descriptor = FetchDescriptor<PendingSyncMutation>()
        let items = (try? context.fetch(descriptor)) ?? []
        pendingCount = items.count
    }

    public func enqueue(
        method: String,
        path: String,
        payload: Data? = nil,
        in context: ModelContext
    ) {
        let mutation = PendingSyncMutation(
            method: method,
            path: path,
            payloadJSON: payload
        )
        context.insert(mutation)
        try? context.save()
        refreshPendingCount(in: context)
        lastSyncNote = "Saved locally — pending sync"
    }

    public func flush(in context: ModelContext) async {
        guard !isSyncing else { return }
        let descriptor = FetchDescriptor<PendingSyncMutation>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        guard let queued = try? context.fetch(descriptor), !queued.isEmpty else {
            pendingCount = 0
            return
        }

        isSyncing = true
        defer {
            isSyncing = false
            refreshPendingCount(in: context)
        }

        for item in queued {
            do {
                try await apiClient.sendMutation(
                    method: item.method,
                    path: item.path,
                    body: item.payloadJSON,
                    idempotencyKey: item.idempotencyKey
                )
                context.delete(item)
                try? context.save()
                lastSyncedAt = .now
                lastSyncNote = "Synced"
            } catch {
                item.retryCount += 1
                item.lastAttemptAt = .now
                try? context.save()
                lastSyncNote = "Saved locally — pending sync"
                break
            }
        }
    }
}
