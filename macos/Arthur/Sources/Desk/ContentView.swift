import AVFoundation
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ContentView: View {
  @Environment(AppModel.self) private var model
  @FocusState private var typing: Bool
  @State private var scrolledAway = false
  @State private var followLiveEdge = true
  @State private var suppressScrollTracking = false
  @State private var seededClusterIDs = false
  @State private var knownClusterIDs: Set<UUID> = []
  #if os(macOS)
  @State private var showReturnHint = false
  @State private var didShowReturnHint = false
  #endif
  @State private var columnVisibility: NavigationSplitViewVisibility = {
    #if os(macOS)
    .detailOnly
    #else
    .automatic
    #endif
  }()
  #if !os(macOS)
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif

  private static let bottomAnchor = "bottom"
  /// Distance from the live edge before we stop pinning (points).
  private static let liveEdgeSlop: CGFloat = 80

  var body: some View {
    @Bindable var model = model
    NavigationSplitView(columnVisibility: $columnVisibility) {
      ConversationSidebar(onOpen: revealConversation)
    } detail: {
      detailColumn
    }
    #if !os(macOS)
    .navigationSplitViewStyle(.balanced)
    #endif
    .onChange(of: typing) { _, on in
      model.composerFocused = on
      #if os(macOS)
      if on, !didShowReturnHint {
        showReturnHint = true
        didShowReturnHint = true
      }
      if !on { showReturnHint = false }
      #endif
    }
    .onAppear {
      #if os(macOS)
      if model.sidebarOpen { columnVisibility = .doubleColumn }
      focusComposerIfAllowed()
      #endif
    }
    #if os(macOS)
    .onChange(of: columnVisibility) { _, visibility in
      let open = visibility != .detailOnly
      if model.sidebarOpen != open { model.sidebarOpen = open }
    }
    .onChange(of: model.sidebarOpen) { _, open in
      let target: NavigationSplitViewVisibility = open ? .doubleColumn : .detailOnly
      if columnVisibility != target { columnVisibility = target }
    }
    #endif
    .onChange(of: model.composerFocusToken) { _, _ in
      focusComposerIfAllowed(forced: true)
    }
    .onChange(of: model.holding) { _, holding in
      if !holding { focusComposerIfAllowed() }
    }
    .onChange(of: model.settingsOpen) { _, open in
      if !open { focusComposerIfAllowed() }
    }
    .onChange(of: model.activeConversationId) {
      knownClusterIDs = []
      seededClusterIDs = false
      followLiveEdge = true
      scrolledAway = false
    }
    #if os(macOS)
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
      guard let window = note.object as? NSWindow, window.isKeyWindow else { return }
      focusComposerIfAllowed()
    }
    #else
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { focusComposerIfAllowed() }
    }
    #endif
  }

  private var detailColumn: some View {
    @Bindable var model = model
    return VStack(spacing: 0) {
      if let notice = model.speakBack {
        SpeakBackBanner(notice: notice) {
          model.dismissSpeakBack()
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
      }
      transcript
        .id(model.activeConversationId)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .navigationTitle(chatTitle)
    #if !os(macOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        newConversationButton
      }
      #if !os(macOS)
      if horizontalSizeClass == .compact {
        ToolbarItem(placement: .primaryAction) {
          phoneMoreMenu
        }
      } else {
        ToolbarItem(placement: .primaryAction) {
          activityButton
        }
        ToolbarItem(placement: .primaryAction) {
          moreMenu
        }
      }
      #else
      ToolbarItem(placement: .primaryAction) {
        activityButton
      }
      ToolbarItem(placement: .primaryAction) {
        moreMenu
      }
      #endif
    }
    .safeAreaBar(edge: .bottom) {
      VStack(alignment: .leading, spacing: 8) {
        if !model.errorText.isEmpty {
          ErrorBanner(text: model.errorText) {
            model.dismissError()
          }
        }
        ComposerBar(
          typing: $typing,
          showReturnHint: macReturnHint
        )
      }
      .padding(.horizontal, 12)
      #if os(macOS)
      .padding(.bottom, 12)
      #else
      .padding(.bottom, horizontalSizeClass == .compact ? 4 : 8)
      #endif
      .padding(.top, 2)
    }
    .sheet(isPresented: $model.memoryOpen) {
      MemoryDesk()
        .environment(model)
        .touchSheet()
    }
    .sheet(isPresented: $model.routinesOpen) {
      RoutinesDesk()
        .environment(model)
        .touchSheet()
    }
    .sheet(isPresented: $model.skillsOpen) {
      SkillsDesk()
        .environment(model)
        .touchSheet()
    }
    .sheet(isPresented: $model.subAgentsOpen) {
      SubAgentDesk()
        .environment(model)
        .touchSheet()
    }
    .sheet(isPresented: $model.activityOpen) {
      ActivityPanel()
        .environment(model)
        .touchSheet()
    }
    .sheet(isPresented: $model.settingsOpen) {
      SettingsView()
        .environment(model)
        .touchSheet()
    }
  }

  /// On the Mac the composer is ready as soon as the window is. On iPhone and
  /// iPad the keyboard stays down until the person taps the field.
  private func focusComposerIfAllowed(forced: Bool = false) {
    guard !model.holding, !model.settingsOpen else { return }
    #if os(macOS)
    model.composerFocused = true
    typing = true
    #else
    guard forced else { return }
    model.composerFocused = true
    typing = true
    #endif
  }

  /// iPhone shows the conversation full screen. iPad keeps the list beside it.
  private func revealConversation() {
    #if !os(macOS)
    let span = DeskMeasure.span(compact: horizontalSizeClass == .compact)
    if DeskMeasure.opensConversationAlone(span) {
      columnVisibility = .detailOnly
    }
    #endif
  }

  private var macReturnHint: Bool {
    #if os(macOS)
    showReturnHint && !model.holding
    #else
    false
    #endif
  }

  private var transcriptInset: CGFloat {
    #if os(macOS)
    DeskMeasure.contentInset(.pad)
    #else
    DeskMeasure.contentInset(DeskMeasure.span(compact: horizontalSizeClass == .compact))
    #endif
  }

  private var chatTitle: String {
    #if os(macOS)
    "Arthur"
    #else
    model.conversations.first { $0.id == model.activeConversationId }?.title ?? "Arthur"
    #endif
  }

  private var newConversationButton: some View {
    Button {
      model.newConversation()
    } label: {
      Label("New conversation", systemImage: "square.and.pencil")
    }
    .disabled(!model.canStartConversation || model.conversationIsEmpty)
    .keyboardShortcut("n", modifiers: .command)
  }

  private var activityButton: some View {
    Button {
      model.activityOpen = true
    } label: {
      Label("Activity", systemImage: "checklist")
    }
    .keyboardShortcut("a", modifiers: [.command, .shift])
    .badge(model.attentionCount > 0 ? Text("\(model.attentionCount)") : nil)
  }

  private var moreMenu: some View {
    Menu {
      Button {
        model.soundOn.toggle()
      } label: {
        Label(
          model.soundOn ? "Sound on" : "Sound off",
          systemImage: model.soundOn ? "speaker.wave.2" : "speaker.slash"
        )
      }
      Button {
        model.memoryOpen = true
      } label: {
        Label("Memory", systemImage: "text.book.closed")
      }
      Button {
        model.routinesOpen = true
      } label: {
        Label("Routines", systemImage: "calendar.badge.clock")
      }
      #if os(macOS)
      Button {
        model.skillsOpen = true
      } label: {
        Label("Skills", systemImage: "list.bullet.clipboard")
      }
      #endif
      Button {
        model.subAgentsOpen = true
      } label: {
        Label("Sub agents", systemImage: "person.2")
      }
      Divider()
      Button("Settings…") { model.settingsOpen = true }
    } label: {
      Label("More", systemImage: "ellipsis.circle")
    }
  }

  #if !os(macOS)
  /// Phone bar: new conversation, and everything else in one menu.
  private var phoneMoreMenu: some View {
    Menu {
      Button {
        model.activityOpen = true
      } label: {
        Label(
          model.attentionCount > 0 ? "Activity (\(model.attentionCount))" : "Activity",
          systemImage: "checklist"
        )
      }
      Button {
        model.soundOn.toggle()
      } label: {
        Label(
          model.soundOn ? "Sound on" : "Sound off",
          systemImage: model.soundOn ? "speaker.wave.2" : "speaker.slash"
        )
      }
      Button {
        model.memoryOpen = true
      } label: {
        Label("Memory", systemImage: "text.book.closed")
      }
      Button {
        model.routinesOpen = true
      } label: {
        Label("Routines", systemImage: "calendar.badge.clock")
      }
      Button {
        model.subAgentsOpen = true
      } label: {
        Label("Sub agents", systemImage: "person.2")
      }
      Divider()
      Button("Settings…") { model.settingsOpen = true }
    } label: {
      Label("More", systemImage: "ellipsis.circle")
    }
    .badge(model.attentionCount > 0 ? Text("\(model.attentionCount)") : nil)
  }
  #endif

  @ViewBuilder
  private var transcript: some View {
    if model.discussion.isEmpty, model.formingText.isEmpty, model.hearingText.isEmpty,
       model.phase != .thinking {
      emptyState
    } else {
      ScrollViewReader { proxy in
        // Built once per pass — stopTarget and the compact-card check used to
        // each rebuild the whole cluster list, once per row on top of that.
        let clusters = transcriptClusters
        let lastArthurId = clusters.last(where: { !$0.fromYou })?.id
        let stopId = model.canCancel ? lastArthurId : nil
        ScrollView {
          // The saved conversation is complete. This window pages from the
          // latest lines so a long thread does not remount the whole history.
          VStack(alignment: .leading, spacing: 20) {
            if model.canRevealEarlier {
              Button("Earlier") { model.revealEarlier() }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minHeight: DeskMeasure.minimumHit, alignment: .leading)
            }
            ForEach(clusters) { cluster in
              TranscriptClusterView(
                cluster: cluster,
                showStop: stopId == cluster.id,
                playEntrance: seededClusterIDs && !knownClusterIDs.contains(cluster.id),
                preferCompact: hallwayCompact && cluster.id == lastArthurId,
                onEdit: { text in
                  model.prefillDraft(text)
                  typing = true
                }
              )
              .background {
                ForEach(cluster.lineIds, id: \.self) { lineId in
                  Color.clear.frame(height: 0).id(lineId)
                }
              }
              .onAppear { knownClusterIDs.insert(cluster.id) }
            }
            if showWorkTrail {
              WorkTrail(line: model.workLine)
            }
            Color.clear.frame(height: 1).id(Self.bottomAnchor)
          }
          .padding(.horizontal, transcriptInset)
          .padding(.top, 12)
          .padding(.bottom, 10)
        }
        #if !os(macOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(followLiveEdge ? .bottom : nil, for: .sizeChanges)
        .onAppear { seedClusterIDsIfNeeded() }
        .onChange(of: model.historyFocus) { _, focus in
          guard let focus else { return }
          proxy.scrollTo(focus, anchor: .center)
        }
        .onChange(of: model.discussion.count) {
          pinToLiveEdgeIfFollowing(proxy)
        }
        .onChange(of: model.formingText) {
          pinToLiveEdgeIfFollowing(proxy)
        }
        .onChange(of: model.streamingReply) {
          pinToLiveEdgeIfFollowing(proxy)
        }
        .onChange(of: model.hearingText) {
          pinToLiveEdgeIfFollowing(proxy)
        }
        .onChange(of: model.discussion.map(\.surfaces.count)) {
          pinToLiveEdgeIfFollowing(proxy)
        }
        .onScrollGeometryChange(for: TranscriptScrollEdge.self) { geo in
          TranscriptScrollEdge(
            height: geo.contentSize.height,
            leftover: geo.contentSize.height - geo.contentOffset.y - geo.containerSize.height
          )
        } action: { old, new in
          noteScrollGeometry(old: old, new: new)
        }
        .onScrollPhaseChange { _, phase in
          if phase == .interacting {
            suppressScrollTracking = false
          }
        }
        .overlay(alignment: .bottom) {
          Group {
            if scrolledAway {
              jumpToLatestButton(proxy)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
          }
          .animation(.easeInOut(duration: 0.18), value: scrolledAway)
        }
      }
    }
  }

  private var transcriptClusters: [TranscriptCluster] {
    var clusters: [TranscriptCluster] = []
    for line in model.visibleDiscussion {
      if var last = clusters.last, last.fromYou == line.fromYou {
        let splitArthurTurn = !line.fromYou
          && !last.turnId.isEmpty
          && !line.turnId.isEmpty
          && last.turnId != line.turnId
        let splitSpeaker = line.fromYou && last.speakerName != line.speakerName
        if !splitArthurTurn && !splitSpeaker {
          last.texts.append(line.text)
          last.surfaces.append(contentsOf: line.surfaces)
          last.lineIds.append(line.id)
          clusters[clusters.count - 1] = last
          continue
        }
      }
      clusters.append(
        TranscriptCluster(
          id: line.id,
          fromYou: line.fromYou,
          texts: [line.text],
          turnId: line.turnId,
          surfaces: line.surfaces,
          speakerName: line.speakerName,
          lineIds: [line.id]
        )
      )
    }
    for i in clusters.indices where !clusters[i].fromYou {
      clusters[i].texts = ArthurProseJoin.coalesce(
        clusters[i].texts,
        oneBubble: !clusters[i].turnId.isEmpty
      )
    }
    let ghost = model.hearingText.trimmingCharacters(in: .whitespacesAndNewlines)
    if !ghost.isEmpty {
      // Same rule as the committed voice line: above this turn's reply only.
      // A settled Arthur cluster keeps its own turn id and stays above.
      let index = VoiceTranscriptOrder.insertionIndex(
        count: clusters.count,
        isYou: { clusters[$0].fromYou },
        turnId: { clusters[$0].turnId },
        turnIsLive: model.arthurTurnIsLive,
        liveKeys: [model.liveArthurTurnId]
      )
      let canMerge = index > 0
        && clusters[index - 1].fromYou
        && clusters[index - 1].speakerName.isEmpty
      if canMerge {
        clusters[index - 1].texts.append(ghost)
        clusters[index - 1].liveLast = true
      } else {
        let ghostCluster = TranscriptCluster(
          id: model.hearingLineId,
          fromYou: true,
          texts: [ghost],
          liveLast: true
        )
        if index >= clusters.count {
          clusters.append(ghostCluster)
        } else {
          clusters.insert(ghostCluster, at: index)
        }
      }
    }
    let streaming = model.streamingReply
    if !streaming.isEmpty {
      let turnKey = model.liveArthurTurnId
      if let idx = clusters.lastIndex(where: { cluster in
        !cluster.fromYou && (
          cluster.id == model.formingLineId ||
          (!turnKey.isEmpty && cluster.turnId == turnKey)
        )
      }) {
        clusters[idx].texts = [streaming]
        clusters[idx].liveLast = true
      } else if !model.formingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        clusters.append(TranscriptCluster(
          id: model.formingLineId,
          fromYou: false,
          texts: [streaming],
          turnId: turnKey,
          lineIds: [model.formingLineId],
          liveLast: true
        ))
      }
    }
    return clusters
  }

  private var showWorkTrail: Bool {
    switch model.work {
    case .none, .speaking: return false
    case .findingWords, .tool: return model.phase == .thinking || model.phase == .speaking
    }
  }

  /// Hallway turns (or a narrow desk) should not force a full weather card.
  private var hallwayCompact: Bool {
    model.lastSurface == .hallway
  }

  private var emptyState: some View {
    DeskSpanHost { span in
      VStack(spacing: 22) {
        ArthurMarkTile(size: 56, shadows: false)
        VStack(spacing: 10) {
          Text("Hello.")
            .font(.largeTitle)
          Text(emptyHint)
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        if !model.holding {
          if DeskMeasure.stacks(span) {
            VStack(spacing: 8) { starterChips }
          } else {
            ViewThatFits(in: .horizontal) {
              HStack(spacing: 8) { starterChips }
              VStack(spacing: 8) { starterChips }
            }
          }
        }
      }
      .padding(.horizontal, DeskMeasure.contentInset(span))
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private var emptyHint: String {
    switch model.phase {
    case .disconnected:
      return model.errorText.isEmpty ? model.healthDetail : "He’ll be here when the intercom is back."
    case .connecting:
      return "Reaching intercom…"
    case .listening:
      return model.handsFree ? "Pause when you're done" : "Release to send"
    default:
      if model.quietTextMode {
        #if os(macOS)
        return "Type below — Space won’t talk"
        #else
        return "Type below. The microphone stays quiet until you hold it."
        #endif
      }
      #if os(macOS)
      return "Click the droplet, or \(model.pttHotkey.display)"
      #else
      return "Hold the microphone, or type below"
      #endif
    }
  }
  @ViewBuilder
  private var starterChips: some View {
    StarterChip("Remind me") {
      model.prefillDraft("Remind me ")
      typing = true
    }
    StarterChip("What’s on today?") {
      model.prefillDraft("What’s on my calendar today?")
      typing = true
    }
    StarterChip("What did we say?") {
      model.prefillDraft("What did we say earlier?")
      typing = true
    }
  }

  private func seedClusterIDsIfNeeded() {
    guard !seededClusterIDs else { return }
    knownClusterIDs.formUnion(transcriptClusters.map(\.id))
    seededClusterIDs = true
  }

  private func noteScrollGeometry(old: TranscriptScrollEdge, new: TranscriptScrollEdge) {
    if suppressScrollTracking { return }
    // Growing content while pinned briefly increases leftover before the
    // follow scroll lands. Do not treat that as the user leaving the edge.
    if followLiveEdge, new.height > old.height + 0.5 { return }
    noteScrollLeftover(new.leftover)
  }

  private func noteScrollLeftover(_ leftover: CGFloat) {
    let away = leftover > Self.liveEdgeSlop
    if away != scrolledAway {
      scrolledAway = away
    }
    if followLiveEdge == away {
      followLiveEdge = !away
    }
  }

  /// Pin without animation so streaming tokens do not ease-scroll every char.
  private func pinToLiveEdgeIfFollowing(_ proxy: ScrollViewProxy) {
    guard followLiveEdge else { return }
    var transaction = Transaction()
    transaction.animation = nil
    withTransaction(transaction) {
      proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
    }
  }

  private func jumpToLatest(_ proxy: ScrollViewProxy) {
    suppressScrollTracking = true
    scrolledAway = false
    followLiveEdge = true
    withAnimation(.easeOut(duration: 0.26)) {
      proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
      suppressScrollTracking = false
    }
  }

  private func jumpToLatestButton(_ proxy: ScrollViewProxy) -> some View {
    Button {
      jumpToLatest(proxy)
    } label: {
      DeskSpanHost { span in
        HStack(spacing: 5) {
          Image(systemName: "chevron.down")
            .font(.subheadline.weight(.semibold))
          Text("Jump to latest")
            .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .frame(minHeight: DeskMeasure.hit(span))
      }
    }
    .buttonStyle(.borderless)
    .glassEffect()
    .help("Scroll to the latest line")
    .accessibilityLabel("Jump to latest")
  }
}

#if DEBUG
#Preview("Empty") {
  ContentView()
    .environment(AppModel.previewCanvas())
    .frame(width: 520, height: 680)
    .preferredColorScheme(.dark)
}

#Preview("Conversation") {
  ContentView()
    .environment(
      AppModel.previewCanvas(
        discussion: [
          DiscussionLine(fromYou: true, text: "What's on this evening?"),
          DiscussionLine(
            fromYou: false,
            text: "Clear, and cooler than yesterday. Nothing else on the desk."
          ),
        ]
      )
    )
    .frame(width: 520, height: 680)
    .preferredColorScheme(.dark)
}

#Preview("Listening") {
  ContentView()
    .environment(ArthurPreviews.listening)
    .frame(width: 520, height: 680)
    .preferredColorScheme(.dark)
}

#Preview("Conversations") {
  ContentView()
    .environment(
      AppModel.previewCanvas(
        history: ArthurPreviews.conversationHistory,
        sidebarOpen: true
      )
    )
    .frame(width: 780, height: 680)
    .preferredColorScheme(.dark)
}
#endif
