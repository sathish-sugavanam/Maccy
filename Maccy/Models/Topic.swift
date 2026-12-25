import Foundation
import SwiftData

@Model
class Topic {
  var name: String = ""
  @Attribute(.unique) var nameKey: String = ""
  var createdAt: Date = Date.now

  @Relationship(deleteRule: .cascade, inverse: \HistoryItem.topic)
  var items: [HistoryItem] = []

  init(name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    self.name = trimmed
    self.nameKey = Self.key(for: trimmed)
    self.createdAt = Date.now
  }

  static func key(for name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }
}
