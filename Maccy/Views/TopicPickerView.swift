import Foundation
import SwiftUI

struct TopicPickerView: View {
  @Environment(\.dismiss) private var dismiss

  let item: HistoryItemDecorator

  @State private var query = ""
  @State private var highlightedRow: Int?
  @State private var errorMessage: String?

  @FocusState private var queryFocused: Bool

  private var trimmedQuery: String {
    query.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var filteredTopics: [Topic] {
    guard !trimmedQuery.isEmpty else {
      return TopicManager.shared.topics
    }

    let key = trimmedQuery.lowercased()
    return TopicManager.shared.topics.filter { $0.nameKey.contains(key) }
  }

  private var canCreate: Bool {
    guard !trimmedQuery.isEmpty else { return false }
    return TopicManager.shared.topic(matching: trimmedQuery) == nil
  }

  private var rowCount: Int {
    filteredTopics.count + (canCreate ? 1 : 0)
  }

  private var createRowIndex: Int? {
    canCreate ? filteredTopics.count : nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(localized("topic_picker_title", "Save to topic"))
        .font(.headline)

      TextField(
        localized("topic_picker_placeholder", "Find or create a topic…"),
        text: $query
      )
      .textFieldStyle(.roundedBorder)
      .focused($queryFocused)
      .accessibilityIdentifier("topic-picker-field")
      .onSubmit(submit)

      if rowCount == 0 {
        Text(localized("topic_picker_empty", "No topics yet. Type a name to create one."))
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(filteredTopics.indices, id: \.self) { index in
              let topic = filteredTopics[index]
              row(title: topic.name, systemImage: "folder", index: index) {
                save(topic: topic)
              }
            }

            if canCreate, let createRowIndex {
              row(
                title: String(
                  format: localized("topic_picker_create", "Create topic “%@”"),
                  trimmedQuery
                ),
                systemImage: "plus",
                index: createRowIndex
              ) {
                saveNewTopic()
              }
              .accessibilityIdentifier("topic-picker-create")
            }
          }
        }
        .frame(maxHeight: 220)
      }

      if let errorMessage {
        Text(errorMessage)
          .foregroundStyle(.red)
          .font(.callout)
          .accessibilityIdentifier("topic-picker-error")
      }

      HStack {
        Spacer()

        Button(localized("topic_picker_cancel", "Cancel"), role: .cancel) {
          dismiss()
        }
        .keyboardShortcut(.cancelAction)

        Button(localized("topic_picker_save", "Save"), action: submit)
          .keyboardShortcut(.defaultAction)
          .disabled(highlightedRow == nil)
      }
    }
    .padding(16)
    .frame(minWidth: 380)
    .onAppear {
      TopicManager.shared.load()
      queryFocused = true
      updateHighlight()
    }
    .onChange(of: query) {
      errorMessage = nil
      updateHighlight()
    }
    .onKeyPress(.upArrow) {
      moveHighlight(-1)
      return .handled
    }
    .onKeyPress(.downArrow) {
      moveHighlight(1)
      return .handled
    }
    .onExitCommand {
      dismiss()
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(localized("topic_picker_title", "Save to topic")))
  }

  private func row(
    title: String,
    systemImage: String,
    index: Int,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: systemImage)
          .frame(width: 14)
        Text(verbatim: title)
          .lineLimit(1)
          .truncationMode(.tail)
        Spacer()
      }
      .padding(.vertical, 4)
      .padding(.horizontal, 6)
      .background(
        index == highlightedRow ? Color.accentColor.opacity(0.2) : .clear,
        in: RoundedRectangle(cornerRadius: 4)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("topic-picker-row")
    .onHover { hovering in
      if hovering {
        highlightedRow = index
      }
    }
  }

  private func submit() {
    guard let highlightedRow else { return }

    if highlightedRow < filteredTopics.count {
      save(topic: filteredTopics[highlightedRow])
    } else if highlightedRow == createRowIndex {
      saveNewTopic()
    }
  }

  private func saveNewTopic() {
    guard let topic = TopicManager.shared.createTopic(named: trimmedQuery) else {
      errorMessage = localized("topic_picker_error", "Unable to save to this topic.")
      return
    }

    save(topic: topic)
  }

  private func save(topic: Topic) {
    guard TopicManager.shared.saveSnapshot(of: item.item, to: topic) != nil else {
      errorMessage = localized("topic_picker_error", "Unable to save to this topic.")
      return
    }

    dismiss()
  }

  private func moveHighlight(_ offset: Int) {
    guard rowCount > 0 else {
      highlightedRow = nil
      return
    }

    let current = highlightedRow ?? 0
    highlightedRow = min(max(current + offset, 0), rowCount - 1)
  }

  private func updateHighlight() {
    guard rowCount > 0 else {
      highlightedRow = nil
      return
    }

    if let exact = filteredTopics.firstIndex(where: { $0.nameKey == trimmedQuery.lowercased() }) {
      highlightedRow = exact
    } else if canCreate {
      highlightedRow = filteredTopics.count
    } else {
      highlightedRow = 0
    }
  }

  private func localized(_ key: String, _ fallback: String) -> String {
    NSLocalizedString(key, value: fallback, comment: "")
  }
}
