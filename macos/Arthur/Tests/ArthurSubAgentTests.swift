import XCTest

final class ArthurSubAgentTests: XCTestCase {
  func testListHidesArthurAndTheMaster() throws {
    let payload = """
    {"count":3,"agents":[
      {"id":"index","name":"index","role":"orchestrator","model":"claude","goal":"route","brevity":"full"},
      {"id":"arthur","name":"Arthur","role":"voice-assistant","model":"z-ai/glm-5.3","goal":"Be Arthur"},
      {"id":"researcher","name":"Researcher","role":"research","model":"google/gemini-3.6-flash",
       "goal":"Answer one question.","brevity":"bullets","capabilities":["/search","/exec"],
       "rules":["Cite a source."],"personality":"Quiet.","created_at":10,"updated_at":11}
    ]}
    """.data(using: .utf8)!
    let agents = SubAgentLibrary.list(from: payload)
    XCTAssertEqual(agents.map(\.id), ["researcher"])
    XCTAssertEqual(agents[0].brevity, "full")
    XCTAssertEqual(agents[0].capabilities, ["/search", "/exec"])
    XCTAssertEqual(agents[0].rules, ["Cite a source."])
    let preserved = try JSONSerialization.jsonObject(with: agents[0].preserved) as? [String: Any]
    XCTAssertNil(preserved?["created_at"])
    XCTAssertNil(preserved?["updated_at"])
    XCTAssertEqual(preserved?["personality"] as? String, "Quiet.")
  }

  func testSuggestIDSkipsReservedAndTakenNames() {
    XCTAssertEqual(SubAgentLibrary.suggestID(name: "News desk", taken: []), "news-desk")
    XCTAssertEqual(SubAgentLibrary.suggestID(name: "Arthur", taken: []), "arthur-2")
    XCTAssertEqual(SubAgentLibrary.suggestID(name: "Index", taken: []), "index-2")
    XCTAssertEqual(SubAgentLibrary.suggestID(name: "!!!", taken: []), "specialist")
    XCTAssertEqual(
      SubAgentLibrary.suggestID(name: "News desk", taken: ["news-desk"]),
      "news-desk-2"
    )
    XCTAssertFalse(SubAgentLibrary.isWritableID("arthur"))
    XCTAssertFalse(SubAgentLibrary.isWritableID("Arthur"))
    XCTAssertFalse(SubAgentLibrary.isWritableID("INDEX"))
    XCTAssertFalse(SubAgentLibrary.isWritableID("has space"))
    XCTAssertFalse(SubAgentLibrary.isCatalogID(String(repeating: "a", count: 65)))
    XCTAssertTrue(SubAgentLibrary.isWritableID(String(repeating: "a", count: 64)))
  }

  func testSaveKeepsFieldsTheEditorDoesNotShow() throws {
    let existing = """
    {"id":"researcher","name":"Researcher","role":"research","goal":"Old.",
     "model":"old","brevity":"full","personality":"Quiet.","max_tokens":256,
     "capabilities":["/search","/mcp"],"rules":["Old rule."],"created_at":10,
     "mode":"standard"}
    """.data(using: .utf8)!
    var draft = SubAgentDraft.editing(
      SubAgent(
        id: "researcher",
        name: "Researcher",
        role: "research",
        goal: "Old.",
        model: "old",
        brevity: "full",
        capabilities: ["/search", "/mcp"],
        rules: ["Old rule."],
        preserved: existing
      )
    )
    draft.name = "Researcher"
    draft.goal = "Answer one question."
    draft.model = "google/gemini-3.6-flash"
    draft.brevity = "lite"
    draft.capabilities = ["/search", "/fetch"]
    draft.rulesText = "Cite a source."
    let data = try XCTUnwrap(SubAgentLibrary.constitutionData(existing: existing, draft: draft))
    let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(body["id"] as? String, "researcher")
    XCTAssertEqual(body["goal"] as? String, "Answer one question.")
    XCTAssertEqual(body["brevity"] as? String, "lite")
    XCTAssertEqual(body["personality"] as? String, "Quiet.")
    XCTAssertEqual(body["max_tokens"] as? Int, 256)
    XCTAssertEqual(body["mode"] as? String, "standard")
    XCTAssertNil(body["created_at"])
    XCTAssertEqual(body["capabilities"] as? [String], ["/search", "/fetch", "/mcp"])
    XCTAssertEqual(body["rules"] as? [String], ["Cite a source."])
  }

  func testNewSpecialistStartsInStandardMode() throws {
    var draft = SubAgentDraft()
    draft.id = "tides"
    draft.name = "Tides"
    draft.role = "Specialist"
    draft.goal = "Report the tide."
    draft.model = "z-ai/glm-5.3"
    let data = try XCTUnwrap(SubAgentLibrary.constitutionData(existing: nil, draft: draft))
    let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(body["mode"] as? String, "standard")
    XCTAssertEqual(body["capabilities"] as? [String], ["/search", "/fetch", "/read"])
    XCTAssertNil(draft.problem)
    draft.id = "arthur"
    XCTAssertEqual(draft.problem, "That id belongs to Arthur.")
  }

  func testModelListAndErrors() {
    let models = """
    {"count":2,"models":[{"id":"google/gemini-3.6-flash"},{"id":""},{"id":"google/gemini-3.6-flash"},{"no":1}]}
    """.data(using: .utf8)!
    XCTAssertEqual(SubAgentLibrary.models(from: models), ["google/gemini-3.6-flash"])
    let error = #"{"error":"agent 'researcher' already exists for this tenant"}"#.data(using: .utf8)!
    XCTAssertEqual(
      SubAgentLibrary.errorMessage(from: error),
      "agent 'researcher' already exists for this tenant"
    )
  }
}
