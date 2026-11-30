import XCTest
@testable import Arthur

final class ArthurDeskTests: XCTestCase {
  private var calendar: Calendar!
  private var locale: Locale!
  private var now: Date!

  override func setUp() {
    super.setUp()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    self.calendar = calendar
    locale = Locale(identifier: "en_US")
    now = Date(timeIntervalSince1970: 1_700_000_000)
  }

  func testPhoneStacksAndOpensTheConversationAlone() {
    XCTAssertEqual(DeskMeasure.span(compact: true), .phone)
    XCTAssertEqual(DeskMeasure.span(compact: false), .pad)
    XCTAssertTrue(DeskMeasure.stacks(.phone))
    XCTAssertFalse(DeskMeasure.stacks(.pad))
    XCTAssertEqual(DeskMeasure.hit(.phone), 44)
    XCTAssertGreaterThan(DeskMeasure.hit(.pad), 0)
    XCTAssertLessThan(DeskMeasure.contentInset(.phone), DeskMeasure.contentInset(.pad))
    XCTAssertTrue(DeskMeasure.opensConversationAlone(.phone))
    XCTAssertFalse(DeskMeasure.opensConversationAlone(.pad))
  }

  func testRowUsesTheSpeakerOnTheStoredLine() {
    let lines = [
      ConversationVoice(fromYou: true, speakerName: "", text: "  "),
      ConversationVoice(fromYou: true, speakerName: "Ada", text: "What about\nthe porch?"),
      ConversationVoice(fromYou: false, speakerName: "ignored", text: "It stays on."),
    ]
    let facts = ConversationList.facts(
      title: "Porch",
      lines: lines,
      updatedAt: now,
      open: true,
      now: now,
      calendar: calendar,
      locale: locale
    )
    XCTAssertEqual(facts.preview, "Arthur: It stays on.")
    XCTAssertTrue(facts.stamp.contains("10:13"))
    XCTAssertTrue(facts.stamp.contains("PM"))
    XCTAssertFalse(facts.stamp.contains("Nov"))
    XCTAssertTrue(facts.accessibilityLabel.hasSuffix(", Open"))
    XCTAssertEqual(
      ConversationList.spoken("What about\nthe porch?", fromYou: true, speakerName: "Ada"),
      "Ada: What about the porch?"
    )
    XCTAssertEqual(ConversationList.speaker(fromYou: true, speakerName: "  "), "You")
    XCTAssertNil(ConversationList.spoken(" \n ", fromYou: false, speakerName: ""))
  }

  func testEmptyConversationSaysNothingYetAndIsNotOpen() {
    let facts = ConversationList.facts(
      title: "New conversation",
      lines: [],
      updatedAt: now,
      open: false,
      now: now,
      calendar: calendar,
      locale: locale
    )
    XCTAssertEqual(facts.preview, "Nothing yet")
    XCTAssertFalse(facts.accessibilityLabel.contains("Open"))
  }

  func testStampFollowsTheDayTheLineChanged() {
    let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
    let weekday = calendar.date(byAdding: .day, value: -3, to: now)!
    let thisYear = calendar.date(byAdding: .day, value: -8, to: now)!
    let lastYear = calendar.date(byAdding: .year, value: -1, to: now)!

    XCTAssertEqual(ConversationList.stamp(yesterday, now: now, calendar: calendar, locale: locale), "Yesterday")
    XCTAssertEqual(ConversationList.stamp(weekday, now: now, calendar: calendar, locale: locale), "Saturday")
    XCTAssertEqual(ConversationList.stamp(thisYear, now: now, calendar: calendar, locale: locale), "Nov 6")
    XCTAssertEqual(ConversationList.stamp(lastYear, now: now, calendar: calendar, locale: locale), "Nov 14, 2022")
  }

  func testSearchKeepsWhoSpokeTheMatchingLine() {
    let thread = HistoryThread(
      id: UUID(),
      title: "Porch",
      updatedAt: now,
      lines: [
        HistoryLine(id: UUID(), text: "Ada asked about the porch", fromYou: true, speakerName: "Ada")
      ]
    )
    let hits = HistorySearch.hits(in: [thread], query: "porch")
    XCTAssertEqual(hits.count, 1)
    XCTAssertTrue(hits[0].fromYou)
    XCTAssertEqual(hits[0].speakerName, "Ada")
    XCTAssertEqual(
      ConversationList.spoken(hits[0].snippet, fromYou: hits[0].fromYou, speakerName: hits[0].speakerName),
      "Ada: Ada asked about the porch"
    )
  }
}
