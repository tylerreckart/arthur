import XCTest

final class ArthurHistoryTests: XCTestCase {
  func testSearchFindsAnOlderDecision() {
    let olderId = UUID()
    let question = UUID()
    let answer = UUID()
    let older = HistoryThread(
      id: olderId,
      title: "Kitchen",
      updatedAt: Date(timeIntervalSinceNow: -40 * 24 * 3600),
      lines: [
        HistoryLine(id: question, text: "What did we decide about the kitchen?"),
        HistoryLine(id: answer, text: "We decided the kitchen stays blue."),
      ]
    )
    let newer = HistoryThread(
      id: UUID(),
      title: "Lights",
      updatedAt: Date(),
      lines: [HistoryLine(id: UUID(), text: "Turn the lights off.")]
    )
    let hits = HistorySearch.hits(in: [newer, older], query: "kitchen stays")
    XCTAssertEqual(hits.count, 1)
    XCTAssertEqual(hits[0].conversationId, olderId)
    XCTAssertEqual(hits[0].lineIndex, 1)
    XCTAssertTrue(hits[0].snippet.localizedCaseInsensitiveContains("blue"))
  }

  func testRecallFindsAnotherThreadAndSkipsTheOpenOne() {
    let zone = TimeZone(secondsFromGMT: 0)!
    let open = UUID()
    let older = UUID(uuidString: "3F2504E0-4F89-41D3-9A0C-0305E82C3301")!
    let threads = [
      RecallThread(
        id: open,
        title: "Lights",
        updatedAt: Date(timeIntervalSince1970: 1_700_100_000),
        lines: [RecallLine(fromYou: true, speakerName: "", text: "The kitchen stays blue.")]
      ),
      RecallThread(
        id: older,
        title: "Kitchen",
        updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
        lines: [
          RecallLine(fromYou: true, speakerName: "", text: "PREFIX WARM"),
          RecallLine(fromYou: true, speakerName: "Ada", text: "What did we decide about the kitchen?"),
          RecallLine(fromYou: false, speakerName: "", text: "We decided the kitchen stays green."),
        ]
      ),
    ]
    let missed = ConversationRecall.search(in: threads, activeId: open, query: "stays blue", timeZone: zone)
    XCTAssertTrue(missed.contains("Nothing matches"))
    XCTAssertFalse(missed.contains("green"))

    let found = ConversationRecall.search(in: threads, activeId: open, query: "stays green", timeZone: zone)
    XCTAssertTrue(found.contains("Kitchen"))
    XCTAssertTrue(found.contains("stays green"))
    XCTAssertTrue(found.contains("2023-11-14"))
    XCTAssertFalse(found.contains("Ada:"))
    XCTAssertFalse(found.contains("PREFIX WARM"))
    XCTAssertFalse(found.contains("stays blue"))
    XCTAssertFalse(found.contains(open.uuidString))

    let asked = ConversationRecall.search(in: threads, activeId: open, query: "decide about the kitchen", timeZone: zone)
    XCTAssertTrue(asked.contains("Ada:"))
    XCTAssertFalse(asked.contains("PREFIX WARM"))

    let listed = ConversationRecall.search(in: threads, activeId: open, query: "", timeZone: zone)
    XCTAssertTrue(listed.contains("Kitchen"))
    XCTAssertFalse(listed.contains("Lights"))

    let read = ConversationRecall.read(in: threads, activeId: open, query: "Kitchen", timeZone: zone)
    XCTAssertTrue(read.contains("stays green"))
    XCTAssertTrue(read.contains(older.uuidString))
    XCTAssertFalse(read.contains("PREFIX WARM"))

    let byPrefix = ConversationRecall.read(in: threads, activeId: open, query: "3F2504E0", timeZone: zone)
    XCTAssertTrue(byPrefix.contains("stays green"))

    let openRead = ConversationRecall.read(in: threads, activeId: open, query: "Lights", timeZone: zone)
    XCTAssertTrue(openRead.contains("open conversation"))
    XCTAssertFalse(openRead.contains("stays blue"))

    let porch = UUID()
    let withSibling = threads + [
      RecallThread(
        id: porch,
        title: "Lights",
        updatedAt: Date(timeIntervalSince1970: 1_699_000_000),
        lines: [RecallLine(fromYou: true, speakerName: "", text: "Leave the porch light on.")]
      ),
    ]
    let otherLights = ConversationRecall.read(in: withSibling, activeId: open, query: "Lights", timeZone: zone)
    XCTAssertTrue(otherLights.contains("porch light"))
    XCTAssertFalse(otherLights.contains("open conversation"))

    let dated = ConversationRecall.read(
      in: [
        RecallThread(
          id: UUID(),
          title: "2023-11-14",
          updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
          lines: [RecallLine(fromYou: false, speakerName: "", text: "Ship the desk.")]
        ),
      ],
      activeId: open,
      query: "2023-11-14",
      timeZone: zone
    )
    XCTAssertTrue(dated.contains("Ship the desk."))
  }

  func testRecallAsksForAnIdWhenTitlesCollideAndOmitsTheHead() {
    let zone = TimeZone(secondsFromGMT: 0)!
    let first = UUID()
    let second = UUID()
    var lines: [RecallLine] = []
    for n in 0..<50 {
      lines.append(RecallLine(fromYou: n.isMultiple(of: 2), speakerName: "", text: "line \(n) of the long thread"))
    }
    let threads = [
      RecallThread(id: first, title: "Notes", updatedAt: Date(timeIntervalSince1970: 1_700_000_000), lines: lines),
      RecallThread(
        id: second,
        title: "Notes",
        updatedAt: Date(timeIntervalSince1970: 1_700_200_000),
        lines: [RecallLine(fromYou: true, speakerName: "", text: "The later note.")]
      ),
    ]
    let collided = ConversationRecall.read(in: threads, activeId: nil, query: "Notes", timeZone: zone)
    XCTAssertTrue(collided.contains("Several conversations match"))
    XCTAssertTrue(collided.contains(first.uuidString))
    XCTAssertTrue(collided.contains(second.uuidString))

    let full = ConversationRecall.read(in: threads, activeId: nil, query: first.uuidString, timeZone: zone)
    XCTAssertTrue(full.contains("Earlier lines omitted."))
    XCTAssertTrue(full.contains("line 49 of the long thread"))
    XCTAssertFalse(full.contains("line 0 of the long thread"))
    XCTAssertFalse(full.contains("PREFIX WARM"))
  }

  func testPagingReachesTheFirstLine() {
    XCTAssertEqual(HistorySearch.shownCount(total: 100, focusIndex: nil), 40)
    XCTAssertEqual(HistorySearch.shownCount(total: 100, focusIndex: 0), 100)
    XCTAssertEqual(HistorySearch.shownCount(total: 100, focusIndex: 70), 40)
    XCTAssertEqual(HistorySearch.shownCount(total: 12, focusIndex: 0), 12)
  }

  func testDeskListsKeepOpenWorkOnly() throws {
    let facts = """
    {"entries":[{"id":7,"title":"Kitchen","content":"Stays blue.","type":"user"}]}
    """.data(using: .utf8)!
    let parsed = DeskLibrary.facts(from: facts)
    XCTAssertEqual(parsed.count, 1)
    XCTAssertEqual(parsed[0].title, "Kitchen")
    XCTAssertEqual(DeskLibrary.restoreBody(parsed[0])["content"] as? String, "Stays blue.")

    let schedules = """
    {"schedules":[
      {"id":3,"message":"Water the plants","schedule_phrase":"tomorrow at 9","status":"active"},
      {"id":4,"message":"Old","schedule_phrase":"yesterday","status":"completed"}
    ]}
    """.data(using: .utf8)!
    XCTAssertEqual(DeskLibrary.schedules(from: schedules).map(\.id), [3])

    let todos = """
    {"todos":[
      {"id":9,"subject":"Buy milk","status":"pending"},
      {"id":10,"subject":"Done","status":"completed"}
    ]}
    """.data(using: .utf8)!
    XCTAssertEqual(DeskLibrary.todos(from: todos).map(\.subject), ["Buy milk"])
  }
}
