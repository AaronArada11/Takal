import Foundation
import SwiftData

@Model
public final class PendingSyncMutation {
    @Attribute(.unique) public var id: String
    public var idempotencyKey: String
    public var method: String
    public var path: String
    public var payloadJSON: Data?
    public var retryCount: Int
    public var createdAt: Date
    public var lastAttemptAt: Date?

    public init(
        id: String = UUID().uuidString,
        idempotencyKey: String = UUID().uuidString,
        method: String,
        path: String,
        payloadJSON: Data? = nil,
        retryCount: Int = 0,
        createdAt: Date = .now,
        lastAttemptAt: Date? = nil
    ) {
        self.id = id
        self.idempotencyKey = idempotencyKey
        self.method = method
        self.path = path
        self.payloadJSON = payloadJSON
        self.retryCount = retryCount
        self.createdAt = createdAt
        self.lastAttemptAt = lastAttemptAt
    }
}
