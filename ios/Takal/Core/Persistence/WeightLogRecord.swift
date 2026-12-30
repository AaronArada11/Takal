import Foundation
import SwiftData

@Model
public final class WeightLogRecord {
    @Attribute(.unique) public var id: String
    public var recordedAt: Date
    public var weightKg: Double
    public var note: String?

    public init(
        id: String = UUID().uuidString,
        recordedAt: Date = .now,
        weightKg: Double,
        note: String? = nil
    ) {
        self.id = id
        self.recordedAt = recordedAt
        self.weightKg = weightKg
        self.note = note
    }
}
