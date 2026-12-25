import Foundation
import SwiftData
import SwiftUI

struct TopicsView: View {
  @Environment(AppState.self) private var appState

  private var topics: [Topic] {
    TopicManager.shared.topics
  }

  private var activeTopicID: Topic.ID? {
    TopicManager.shared.activeTopic?.id
  }

  var body: some View {
    if !topics.isEmpty {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 4) {
          ForEach(topics, id: \.id) { topic in
            topicButton(topic)
          }
        }
        .padding(.horizontal, Popup.horizontalPadding)
      }
      .frame(height: Popup.itemHeight + 2)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(NSLocalizedString("topics_section_title", value: "Topics", comment: "")))
      .accessibilityIdentifier("topics-scroll-view")
    }
  }

  private func topicButton(_ topic: Topic) -> some View {
    let isActive = activeTopicID == topic.id
    let count = topic.items.count

    return Button {
      select(topic)
    } label: {
      HStack(spacing: 3) {
        Image(systemName: "folder")
          .imageScale(.small)
        Text(verbatim: topic.name)
          .lineLimit(1)
          .truncationMode(.tail)
        if count > 0 {
          Text(verbatim: "\(count)")
            .font(.caption2)
            .foregroundStyle(isActive ? Color.white.opacity(0.8) : .secondary)
        }
        if isActive {
          Image(systemName: "xmark.circle.fill")
            .imageScale(.small)
        }
      }
      .padding(.horizontal, 7)
      .frame(height: Popup.itemHeight)
      .frame(maxWidth: 160, alignment: .leading)
      .foregroundStyle(isActive ? Color.white : .primary)
      .background(
        isActive ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.12),
        in: Capsule()
      )
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(accessibilityLabel(for: topic, isActive: isActive)))
    .accessibilityIdentifier("topic-button")
    .help(Text(verbatim: topic.name))
  }

  private func accessibilityLabel(for topic: Topic, isActive: Bool) -> String {
    let count = topic.items.count
    if isActive {
      let active = NSLocalizedString(
        "topic_active_accessibility_value",
        value: "active topic",
        comment: ""
      )
      return "\(topic.name), \(count), \(active)"
    }

    return "\(topic.name), \(count)"
  }

  private func select(_ topic: Topic) {
    if activeTopicID == topic.id {
      appState.history.exitTopic()
    } else {
      appState.history.enterTopic(topic)
    }
  }
}
