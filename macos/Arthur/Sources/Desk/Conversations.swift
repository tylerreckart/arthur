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
                ConversationRowLabel(facts: searchFacts(hit))
              }
              .buttonStyle(.plain)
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
              ConversationRowLabel(facts: facts(item))
            }
            .buttonStyle(.plain)
            .listRowBackground(
              item.id == model.activeConversationId ? Color.primary.opacity(0.08) : nil
            )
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
            ConversationRowLabel(facts: searchFacts(hit))
          }
          .buttonStyle(.plain)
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
        ConversationRowLabel(facts: facts(item))
          .tag(item.id)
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

  private func facts(_ item: DeskConversation) -> ConversationRowFacts {
    ConversationList.facts(
      title: item.title,
      lines: item.lines.map {
        ConversationVoice(fromYou: $0.fromYou, speakerName: $0.speakerName, text: $0.text)
      },
      updatedAt: item.updatedAt,
      open: item.id == model.activeConversationId
    )
  }

  private func searchFacts(_ hit: HistoryHit) -> ConversationRowFacts {
    let preview = ConversationList.spoken(hit.snippet, fromYou: hit.fromYou, speakerName: hit.speakerName)
      ?? hit.snippet
    let stamp = ConversationList.stamp(hit.updatedAt)
    let open = hit.conversationId == model.activeConversationId
    return ConversationRowFacts(
      title: hit.title,
      preview: preview,
      stamp: stamp,
      open: open,
      accessibilityLabel: ConversationList.accessibilityLabel(
        title: hit.title, preview: preview, stamp: stamp, open: open
      )
    )
  }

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

  #endif
}

struct ConversationRowLabel: View {
  var facts: ConversationRowFacts

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(facts.title)
          .font(.body.weight(facts.open ? .semibold : .regular))
          .foregroundStyle(.primary)
          .lineLimit(1)
        Text(facts.preview)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 8) {
        Text(facts.stamp)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
        if facts.open {
          Circle()
            .fill(Color.accentColor)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
        }
      }
    }
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity, minHeight: DeskMeasure.minimumHit, alignment: .leading)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityLabel(facts.accessibilityLabel)
  }
}
