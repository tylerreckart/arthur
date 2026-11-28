import XCTest

final class ArthurWorkTests: XCTestCase {
  func testNamedSpecialistsReplaceTheGenericBeat() {
    let names = ["researcher": "Researcher", "news-desk": "News desk", "tides": "Tides"]
    XCTAssertEqual(
      WorkState.describe("delegate", agents: ["researcher"], names: names),
      "Researcher is looking."
    )
    XCTAssertEqual(
      WorkState.describe("parallel", agents: ["researcher", "news-desk"], names: names),
      "Researcher and News desk are looking."
    )
    XCTAssertEqual(
      WorkState.describe("parallel", agents: ["researcher", "news-desk", "tides"], names: names),
      "Researcher, News desk, and Tides are looking."
    )
    XCTAssertEqual(
      WorkState.describe(
        "parallel",
        agents: ["researcher", "news-desk", "tides", "markets"],
        names: names
      ),
      "Researcher, News desk, Tides, and 1 more are looking."
    )
    XCTAssertEqual(
      WorkState.describe("parallel", agents: ["researcher", "researcher"], names: names),
      "Researcher is looking at two parts."
    )
  }

  func testALoneChildToolKeepsTheirName() {
    let names = ["researcher": "Researcher"]
    XCTAssertEqual(
      WorkState.describe("fetch", agents: ["researcher"], names: names),
      "Researcher is reading a page."
    )
    XCTAssertEqual(
      WorkState.describe("fetch", agents: ["researcher", "news-desk"], names: names),
      "Researcher and News desk are looking."
    )
  }

  func testClosedChildrenAndMissingNames() {
    XCTAssertEqual(WorkState.describe("synthesis", agents: []), "Pulling that together.")
    XCTAssertEqual(WorkState.describe("delegate", agents: []), "Getting a second look.")
    XCTAssertEqual(WorkState.describe("parallel", agents: []), "Looking into a few things at once.")
    XCTAssertEqual(WorkState.describe("search"), "Looking something up.")
    XCTAssertEqual(
      WorkState.describe("conversations.search"),
      "Looking through earlier conversations."
    )
    XCTAssertEqual(
      WorkState.describe("delegate", agents: ["news-desk"]),
      "News desk is looking."
    )
    XCTAssertEqual(
      WorkState.tool("delegate", agents: ["researcher"]).line(names: ["researcher": "Researcher"]),
      "Researcher is looking."
    )
  }
}
