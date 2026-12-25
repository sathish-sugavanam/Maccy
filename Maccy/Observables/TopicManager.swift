import Foundation
import Observation
import SwiftData

@Observable
final class TopicManager {
  static let shared = TopicManager()

  private let sorter = Sorter()
  private let search = Search()

  private(set) var topics: [Topic] = []
  private(set) var activeTopic: Topic?
  private(set) var activeItems: [HistoryItemDecorator] = []
  private(set) var filteredActiveItems: [HistoryItemDecorator] = []

  var isActive: Bool { activeTopic != nil }

  @MainActor
  func load(searchQuery: String = "") {
    let descriptor = FetchDescriptor<Topic>(
      sortBy: [SortDescriptor(\.createdAt), SortDescriptor(\.name)]
    )
    topics = (try? Storage.shared.context.fetch(descriptor)) ?? []

    guard let active = activeTopic else { return }
    guard let refreshed = topics.first(where: { $0.id == active.id }) else {
      exit()
      return
    }

    activeTopic = refreshed
    rebuildActiveItems()
    updateSearchResults(searchQuery)
  }

  @MainActor
  func topic(matching name: String) -> Topic? {
    let key = Topic.key(for: name)
    guard !key.isEmpty else { return nil }
    return topics.first { $0.nameKey == key }
  }

  @MainActor
  @discardableResult
  func createTopic(named name: String) -> Topic? {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if let existing = topic(matching: trimmed) {
      return existing
    }

    let topic = Topic(name: trimmed)
    Storage.shared.context.insert(topic)

    do {
      try Storage.shared.context.save()
    } catch {
      Storage.shared.context.delete(topic)
      return nil
    }

    topics.append(topic)
    topics.sort { lhs, rhs in
      lhs.createdAt == rhs.createdAt ? lhs.name < rhs.name : lhs.createdAt < rhs.createdAt
    }
    return topic
  }

  @MainActor
  @discardableResult
  func saveSnapshot(of source: HistoryItem, to topic: Topic) -> HistoryItem? {
    let snapshot = HistoryItem()
    Storage.shared.context.insert(snapshot)
    snapshot.application = source.application
    snapshot.firstCopiedAt = source.firstCopiedAt
    snapshot.lastCopiedAt = source.lastCopiedAt
    snapshot.numberOfCopies = source.numberOfCopies
    snapshot.title = source.title
    snapshot.pin = nil
    snapshot.contents = source.contents.map { content in
      HistoryItemContent(type: content.type, value: content.value)
    }
    snapshot.topic = topic

    do {
      try Storage.shared.context.save()
    } catch {
      Storage.shared.context.delete(snapshot)
      return nil
    }

    if activeTopic?.id == topic.id {
      rebuildActiveItems()
      filteredActiveItems = activeItems
    }

    return snapshot
  }

  @MainActor
  func deleteSnapshot(_ item: HistoryItemDecorator) {
    guard let activeTopic, item.item.topic?.id == activeTopic.id else { return }

    Storage.shared.context.delete(item.item)
    do {
      try Storage.shared.context.save()
    } catch {
      return
    }

    activeItems.removeAll { $0 == item }
    filteredActiveItems.removeAll { $0 == item }
  }

  @MainActor
  func enter(_ topic: Topic) {
    activeTopic = topic
    rebuildActiveItems()
    filteredActiveItems = activeItems
  }

  @MainActor
  func exit() {
    activeTopic = nil
    activeItems = []
    filteredActiveItems = []
  }

  @MainActor
  func updateSearchResults(_ query: String) {
    guard !query.isEmpty else {
      filteredActiveItems = activeItems
      return
    }

    let results = search.search(string: query, within: activeItems)
    filteredActiveItems = results.map { result in
      let item = result.object
      item.highlight(query, result.ranges)
      return item
    }
  }

  @MainActor
  private func rebuildActiveItems() {
    guard let activeTopic else {
      activeItems = []
      return
    }

    activeItems = sorter.sort(activeTopic.items).map { HistoryItemDecorator($0) }
  }
}
