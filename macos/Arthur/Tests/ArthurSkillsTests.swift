import XCTest

final class ArthurSkillsTests: XCTestCase {
  func testSkillContextListsSteps() {
    let skill = SkillPlaybook(
      id: "1",
      name: "Kitchen",
      when: "Before cooking",
      steps: ["Preheat", "Prep"],
      approvalBoundary: "Ask before ordering"
    )
    let text = skill.contextText
    XCTAssertTrue(text.contains("Skill: Kitchen"))
    XCTAssertTrue(text.contains("When: Before cooking"))
    XCTAssertTrue(text.contains("1. Preheat"))
    XCTAssertTrue(text.contains("Approval: Ask before ordering"))
  }

  func testMatchRunPhrases() {
    let skills = [
      SkillPlaybook(id: "1", name: "Kitchen", when: "", steps: ["a"], approvalBoundary: ""),
    ]
    XCTAssertEqual(SkillsStore.matchRun(in: "Run the kitchen skill", skills: skills)?.id, "1")
    XCTAssertEqual(SkillsStore.matchRun(in: "please run skill Kitchen now", skills: skills)?.id, "1")
    XCTAssertNil(SkillsStore.matchRun(in: "what is the weather", skills: skills))
  }

  func testHealthFailureString() {
    let ok: [String: Any] = [
      "ok": true,
      "whisper": ["ready": true],
      "kokoro": ["ready": true],
      "arbiter": ["reachable": true],
    ]
    XCTAssertNil(AppModel.healthFailure(from: ok))
    let bad: [String: Any] = [
      "ok": false,
      "whisper": ["ready": false],
      "kokoro": ["ready": true],
      "arbiter": ["reachable": false],
    ]
    XCTAssertEqual(AppModel.healthFailure(from: bad), "whisper, arbiter down")
  }
}
