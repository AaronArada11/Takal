import Foundation

public struct SharedImportPayload: Codable, Equatable, Sendable {
    public let id: String
    public let rawText: String
    public let sourceURL: String?
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        rawText: String,
        sourceURL: String? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.rawText = rawText
        self.sourceURL = sourceURL
        self.createdAt = createdAt
    }
}

public enum SharedImportBridge {
    public static let appGroupID = "group.com.takal.shared"
    public static let pendingPayloadKey = "takal.pending_recipe_import_payload"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    public static func savePendingImport(_ payload: SharedImportPayload) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        defaults.set(data, forKey: pendingPayloadKey)
    }

    public static func loadPendingImport() -> SharedImportPayload? {
        guard let data = defaults.data(forKey: pendingPayloadKey) else { return nil }
        return try? JSONDecoder().decode(SharedImportPayload.self, from: data)
    }

    public static func clearPendingImport() {
        defaults.removeObject(forKey: pendingPayloadKey)
    }
}
