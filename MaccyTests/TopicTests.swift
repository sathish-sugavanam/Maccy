import AppKit
import Defaults
import SwiftData
import Testing
@testable import Maccy

extension SharedStateTests {
  @MainActor
  final class TopicTests {
    let savedSize = Defaults[.size]
    let savedSortBy = Defaults[.sortBy]
    let savedPinOrder = Defaults[.pinOrder]
    let savedPinTo = Defaults[.pinTo]
    let history = History.shared
    let topics = TopicManager.shared

    init() throws {
      history.clearAll()
      try resetTopics()
      Defaults[.size] = 10
      Defaults[.sortBy] = .firstCopiedAt
      Defaults[.pinOrder] = PinOrder()
      Defaults[.pinTo] = .bottom
    }

    deinit {
      Defaults[.size] = savedSize
      Defaults[.sortBy] = savedSortBy
      Defaults[.pinOrder] = savedPinOrder
      Defaults[.pinTo] = savedPinTo
    }

    @Test("Saving creates an independent, persistent snapshot")
    func savingCreatesIndependentSnapshot() throws {
      let source = history.add(historyItem("snapshot"))
      let topic = try #require(topics.createTopic(named: "Commands"))

      let snapshot = try #require(topics.saveSnapshot(of: source.item, to: topic))

      #expect(snapshot.id != source.item.id)
      #expect(snapshot.topic?.id == topic.id)
      #expect(snapshot.pin == nil)
      #expect(source.item.topic == nil)
      #expect(snapshot.title == source.item.title)
      #expect(Set(snapshot.contents.map(\.id)) != Set(source.item.contents.map(\.id)))
      #expect(snapshot.contents.map(\.type) == source.item.contents.map(\.type))
      #expect(snapshot.contents.first?.value == source.item.contents.first?.value)
    }

    @Test("Snapshots survive history pruning")
    func snapshotsSurvivePruning() throws {
      Defaults[.size] = 3
      let topic = try #require(topics.createTopic(named: "Keep"))
      let source = history.add(historyItem("keep me"))
      _ = try #require(topics.saveSnapshot(of: source.item, to: topic))

      for index in 0..<10 {
        history.add(historyItem("filler \(index)"))
      }

      let snapshotCount = try Storage.shared.context.fetchCount(
        FetchDescriptor<HistoryItem>(predicate: #Predicate { $0.topic != nil })
      )
      #expect(snapshotCount == 1)
      #expect(topic.items.count == 1)
    }

    @Test("Clear keeps topic snapshots")
    func clearKeepsSnapshots() throws {
      let topic = try #require(topics.createTopic(named: "Keep"))
      let source = history.add(historyItem("kept"))
      _ = try #require(topics.saveSnapshot(of: source.item, to: topic))
      history.add(historyItem("cleared"))

      history.clear()

      #expect(topic.items.count == 1)
      #expect(history.items.toArray().isEmpty)
    }

    @Test("Clear-all keeps topic snapshots and their contents")
    func clearAllKeepsSnapshots() throws {
      let topic = try #require(topics.createTopic(named: "Long commands"))
      let source = history.add(historyItem("llama-server --port 8080"))
      let snapshot = try #require(topics.saveSnapshot(of: source.item, to: topic))
      let snapshotContent = try #require(snapshot.contents.first)

      history.add(historyItem("unpinned"))
      let pinned = history.add(historyItem("pinned"))
      history.togglePin(pinned)

      history.clearAll()

      let storedTopics = try Storage.shared.context.fetch(FetchDescriptor<Topic>())
      #expect(storedTopics.count == 1)

      let storedSnapshot = try #require(storedTopics.first?.items.first)
      #expect(storedSnapshot.id == snapshot.id)
      #expect(storedSnapshot.topic?.id == topic.id)
      #expect(storedSnapshot.contents.count == 1)
      #expect(storedSnapshot.contents.first?.value == snapshotContent.value)
    }

    @Test("Normal delete cannot remove a topic snapshot")
    func normalDeleteRejectsSnapshot() throws {
      let topic = try #require(topics.createTopic(named: "Keep"))
      let source = history.add(historyItem("kept"))
      let snapshot = try #require(topics.saveSnapshot(of: source.item, to: topic))

      history.delete(HistoryItemDecorator(snapshot))

      #expect(topic.items.count == 1)
    }

    @Test("All captured types are copied")
    func allTypesAreCopied() throws {
      let topic = try #require(topics.createTopic(named: "Mixed"))

      let textSource = history.add(historyItem("plain text"))
      let imageData = Data(repeating: 0x42, count: 32)
      let imageSource = history.add(historyItem(imageData, .tiff))
      let url = URL(fileURLWithPath: "/tmp/notes.txt")
      let fileSource = history.add(historyItem(url))

      for source in [textSource, imageSource, fileSource] {
        let snapshot = try #require(topics.saveSnapshot(of: source.item, to: topic))
        #expect(Set(snapshot.contents.map(\.type)) == Set(source.item.contents.map(\.type)))
        for content in source.item.contents {
          #expect(snapshot.contents.contains { $0.type == content.type && $0.value == content.value })
        }
      }

      #expect(topic.items.count == 3)
    }

    @Test("Topic names are trimmed and unique case-insensitively")
    func topicNamesAreNormalized() throws {
      let topic = try #require(topics.createTopic(named: "  Work  "))
      #expect(topic.name == "Work")
      #expect(topic.nameKey == "work")

      let reused = try #require(topics.createTopic(named: "work"))
      #expect(reused.id == topic.id)

      #expect(topics.createTopic(named: "   ") == nil)
      #expect(topics.topics.count == 1)
    }

    @Test("Snapshots are excluded from normal history")
    func snapshotsAreExcludedFromNormalHistory() async throws {
      let topic = try #require(topics.createTopic(named: "Keep"))
      let source = history.add(historyItem("normal"))
      _ = try #require(topics.saveSnapshot(of: source.item, to: topic))

      try await history.load()

      #expect(history.historyItems.count == 1)
      #expect(history.historyItems.first?.item.id == source.item.id)
      #expect(history.items.toArray().count == 1)
    }

    @Test("Explicit deletion is scoped to the active topic")
    func explicitDeletionIsScopedToActiveTopic() throws {
      let first = try #require(topics.createTopic(named: "First"))
      let second = try #require(topics.createTopic(named: "Second"))
      let source = history.add(historyItem("kept"))
      _ = try #require(topics.saveSnapshot(of: source.item, to: first))
      let secondSnapshot = try #require(topics.saveSnapshot(of: source.item, to: second))

      topics.enter(first)
      let firstDecorator = try #require(topics.activeItems.first)
      topics.deleteSnapshot(firstDecorator)

      #expect(first.items.isEmpty)
      #expect(second.items.count == 1)

      topics.deleteSnapshot(HistoryItemDecorator(secondSnapshot))
      #expect(second.items.count == 1)
      #expect(second.items.first?.id == secondSnapshot.id)
    }

    @Test("Search within a topic filters snapshots only")
    func searchFiltersActiveTopic() throws {
      let topic = try #require(topics.createTopic(named: "Commands"))
      for value in ["llama-server", "git status"] {
        let source = history.add(historyItem(value))
        _ = try #require(topics.saveSnapshot(of: source.item, to: topic))
      }

      topics.enter(topic)
      topics.updateSearchResults("llama")

      #expect(topics.filteredActiveItems.count == 1)
      #expect(topics.filteredActiveItems.first?.title.contains("llama") == true)
    }

    private func resetTopics() throws {
      let context = Storage.shared.context
      let storedTopics = try context.fetch(FetchDescriptor<Topic>())
      storedTopics.forEach(context.delete)
      if !storedTopics.isEmpty {
        try context.save()
      }

      topics.exit()
      topics.load()
    }

    private func historyItem(_ value: String) -> HistoryItem {
      let contents = [
        HistoryItemContent(
          type: NSPasteboard.PasteboardType.string.rawValue,
          value: value.data(using: .utf8)
        )
      ]
      let item = HistoryItem()
      Storage.shared.context.insert(item)
      item.contents = contents
      item.numberOfCopies = 1
      item.title = item.generateTitle()

      return item
    }

    private func historyItem(_ data: Data?, _ type: NSPasteboard.PasteboardType) -> HistoryItem {
      let contents = [
        HistoryItemContent(type: type.rawValue, value: data)
      ]
      let item = HistoryItem()
      Storage.shared.context.insert(item)
      item.contents = contents
      item.numberOfCopies = 1
      item.title = item.generateTitle()

      return item
    }

    private func historyItem(_ value: URL) -> HistoryItem {
      let contents = [
        HistoryItemContent(
          type: NSPasteboard.PasteboardType.fileURL.rawValue,
          value: value.dataRepresentation
        ),
        HistoryItemContent(
          type: NSPasteboard.PasteboardType.string.rawValue,
          value: value.lastPathComponent.data(using: .utf8)
        )
      ]
      let item = HistoryItem()
      Storage.shared.context.insert(item)
      item.contents = contents
      item.numberOfCopies = 1
      item.title = item.generateTitle()

      return item
    }
  }
}
