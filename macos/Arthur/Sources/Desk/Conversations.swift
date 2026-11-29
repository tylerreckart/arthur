import SwiftUI

struct DeskConversation: Identifiable, Equatable, Codable {
  var id: UUID
  var title: String
  var updatedAt: Date
  var serverConversationId: Int64
  /// True until Intercom acknowledges a brand-new server conversation.
  var needsFreshServer: Bool = false
  var lines: [DiscussionLine]

  static func title(for lines: [DiscussionLine]) -> String {
    let raw = lines.first(where: \.fromYou)?.text ?? ""
    let flat = raw
      .replacingOccurrences(of: "\n", with: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if flat.isEmpty { return "New conversation" }
    if flat.count <= 42 { return flat }
    let end = flat.index(flat.startIndex, offsetBy: 42)
    return flat[..<end].trimmingCharacters(in: .whitespaces) + "…"
  }

  static func empty(serverConversationId: Int64 = 0, needsFreshServer: Bool = false) -> DeskConversation {
    DeskConversation(
      id: UUID(),
      title: "New conversation",
      updatedAt: Date(),
      serverConversationId: serverConversationId,
      needsFreshServer: needsFreshServer,
      lines: []
    )
  }
}

struct ConversationLibrary: Equatable, Codable {
  var activeId: UUID
  var conversations: [DeskConversation]

  static func imported(lines: [DiscussionLine]) -> ConversationLibrary {
    var item = DeskConversation.empty()
    item.lines = lines
    item.title = DeskConversation.title(for: lines)
    return ConversationLibrary(activeId: item.id, conversations: [item])
  }
}

struct ConversationSidebar: View {
  @Environment(AppModel.self) private var model
  /// Called after a conversation is chosen. iPhone uses this to show the chat.
  var onOpen: () -> Void = {}
  #if !os(macOS)
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif

  var body: some View {
    #if os(macOS)
    macBody
    #else
    touchBody
    #endif
  }

  #if os(macOS)
  private var macBody: some View {
    @Bindable var model = model
    return VStack(spacing: 0) {
      Button {
        model.newConversation()
      } label: {
        Label("New conversation", systemImage: "square.and.pencil")
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .buttonStyle(.borderless)
      .disabled(!model.canStartConversation || model.conversationIsEmpty)
      .help("New conversation")
      .padding(.horizontal, 12)
      .padding(.vertical, 6)

      if !model.sidebarNotice.isEmpty {
        Text(model.sidebarNotice)
          .font(.caption).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 6)
      }
      searchList
    }
    .searchable(text: $model.historyQuery, placement: .sidebar, prompt: "Search")
    .navigationSplitViewColumnWidth(min: 196, ideal: 232, max: 280)
  }
  #else
  @ViewBuilder
  private var touchBody: some View {
    if horizontalSizeClass == .compact {
      touchChrome
    } else {
      touchChrome.navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 460)
    }
  }

  private var touchChrome: some View {
    @Bindable var model = model
    return styledTouchList
      .navigationTitle("Arthur")
      .navigationBarTitleDisplayMode(horizontalSizeClass == .compact ? .large : .inline)
      .searchable(text: $model.historyQuery, prompt: "Search conversations")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button {
            beginNew()
          } label: {
            Label("New conversation", systemImage: "square.and.pencil")
          }
          .disabled(!model.canStartConversation || model.conversationIsEmpty)
        }
      }
      .safeAreaInset(edge: .top, spacing: 0) {
        if !model.sidebarNotice.isEmpty {
          Text(model.sidebarNotice)
            .font(.subheadline)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
      }
  }

  private var touchList: some View {
    @Bindable var model = model
    return List {
      if searching {
        if model.historyHits.isEmpty {
          ContentUnavailableView(
            "No matches",
            systemImage: "magnifyingglass",
            description: Text("Nothing in your conversations matches “\(model.historyQuery)”.")
          )
        } else {
          Section("Matches") {
            ForEach(model.historyHits) { hit in
              Button {
                model.openHistory(hit)
                if model.activeConversationId == hit.conversationId {
                  onOpen()
                }
              } label: {
                VStack(alignment: .leading, spacing: 4) {
                  Text(hit.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                  Text(hit.snippet)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .accessibilityLabel("\(hit.title), \(hit.snippet)")
            }
          }
        }
      } else if model.listedConversations.isEmpty {
        ContentUnavailableView(
          "No conversations",
          systemImage: "bubble.left.and.bubble.right",
          description: Text("Start one with the pencil.")
        )
      } else {
        Section("Conversations") {
          ForEach(model.listedConversations) { item in
            Button {
              let before = model.activeConversationId
              model.openConversation(item.id)
              if item.id == before || model.activeConversationId == item.id {
                onOpen()
              }
            } label: {
              conversationRow(item)
            }
            .buttonStyle(.plain)
            .listRowBackground(
              item.id == model.activeConversationId ? Color.primary.opacity(0.08) : nil
            )
            .accessibilityLabel("\(item.title), \(preview(item)), \(touchStamp(item.updatedAt))")
          }
        }
      }
    }
  }

  @ViewBuilder
  private var styledTouchList: some View {
    if horizontalSizeClass == .compact {
      touchList.listStyle(.insetGrouped)
    } else {
      touchList.listStyle(.sidebar)
    }
  }
  #endif

  #if os(macOS)
  @ViewBuilder
  private var searchList: some View {
    if model.historyQuery.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 {
      if model.historyHits.isEmpty {
        Text("Nothing matches \u{201C}\(model.historyQuery)\u{201D}")
          .font(.callout).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        Spacer()
      } else {
      List {
        ForEach(model.historyHits) { hit in
          Button {
            model.openHistory(hit)
          } label: {
            VStack(alignment: .leading, spacing: 3) {
              Text(hit.title)
                .font(.body)
                .lineLimit(1)
              Text(hit.snippet)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            }
            .padding(.vertical, 4)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("\(hit.title), \(hit.snippet)")
        }
      }
      .listStyle(.sidebar)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    } else {
      conversationList
    }
  }

  private var conversationList: some View {
    List(selection: selection) {
      ForEach(model.listedConversations) { item in
        VStack(alignment: .leading, spacing: 3) {
          Text(item.title)
            .font(.body)
            .lineLimit(2)
          Text(stamp(item.updatedAt))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .tag(item.id)
        .accessibilityLabel("\(item.title), \(stamp(item.updatedAt))")
      }
    }
    .listStyle(.sidebar)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var selection: Binding<UUID?> {
    Binding(
      get: { model.activeConversationId },
      set: { id in
        guard let id else { return }
        model.openConversation(id)
        onOpen()
      }
    )
  }
  #endif

  #if os(macOS)
  private func stamp(_ date: Date) -> String {
    if Calendar.current.isDateInToday(date) {
      return date.formatted(date: .omitted, time: .shortened)
    }
    return date.formatted(date: .abbreviated, time: .omitted)
  }
  #endif

  #if !os(macOS)
  private var searching: Bool {
    model.historyQuery.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
  }

  private func beginNew() {
    model.newConversation()
    if model.sidebarNotice.isEmpty {
      onOpen()
    }
  }

  private func conversationRow(_ item: DeskConversation) -> some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(item.title)
          .font(.body.weight(item.id == model.activeConversationId ? .semibold : .regular))
          .foregroundStyle(.primary)
          .lineLimit(1)
        Text(preview(item))
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 8) {
        Text(touchStamp(item.updatedAt))
          .font(.caption)
          .foregroundStyle(.secondary)
        if item.id == model.activeConversationId {
          Circle()
            .fill(Color.accentColor)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
        }
      }
    }
    .padding(.vertical, 8)
    .contentShape(Rectangle())
  }

  private func preview(_ item: DeskConversation) -> String {
    guard let line = item.lines.last(where: {
      !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }) else {
      return "Nothing yet"
    }
    let who = line.fromYou ? "You" : "Arthur"
    let flat = line.text
      .replacingOccurrences(of: "\n", with: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return "\(who): \(flat)"
  }

  private func touchStamp(_ date: Date) -> String {
    if Calendar.current.isDateInToday(date) {
      return date.formatted(date: .omitted, time: .shortened)
    }
    if Calendar.current.isDateInYesterday(date) {
      return "Yesterday"
    }
    return date.formatted(.dateTime.month(.abbreviated).day())
  }
  #endif
}
