import Foundation
import SwiftData

@Model
public final class RecipeImportDraftRecord {
    @Attribute(.unique) public var id: String
    public var rawInput: String
    public var sourceURL: String?
    public var extractedTitle: String
    public var createdAt: Date
    public var isConfirmed: Bool

    public init(
        id: String = UUID().uuidString,
        rawInput: String,
        sourceURL: String? = nil,
        extractedTitle: String,
        createdAt: Date = .now,
        isConfirmed: Bool = false
    ) {
        self.id = id
        self.rawInput = rawInput
        self.sourceURL = sourceURL
        self.extractedTitle = extractedTitle
        self.createdAt = createdAt
        self.isConfirmed = isConfirmed
    }
}
