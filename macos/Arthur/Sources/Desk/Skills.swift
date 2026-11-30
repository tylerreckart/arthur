import Foundation

/// Local skill playbook. Stored under Application Support; not an Arbiter API.
struct SkillPlaybook: Equatable, Identifiable, Codable {
  var id: String
  var name: String
  var when: String
  var steps: [String]
  var approvalBoundary: String

  enum CodingKeys: String, CodingKey {
    case id, name, when, steps
    case approvalBoundary = "approval_boundary"
  }

  var contextText: String {
    var lines: [String] = []
    lines.append("Skill: \(name)")
    if !when.isEmpty { lines.append("When: \(when)") }
    if !approvalBoundary.isEmpty {
      lines.append("Approval: \(approvalBoundary)")
    }
    if !steps.isEmpty {
      lines.append("Steps:")
      for (i, step) in steps.enumerated() {
        lines.append("\(i + 1). \(step)")
      }
    }
    return lines.joined(separator: "\n")
  }
}

enum SkillsStore {
  static func load() -> [SkillPlaybook] {
    guard let data = try? Data(contentsOf: url()),
          let rows = try? JSONDecoder().decode([SkillPlaybook].self, from: data)
    else { return [] }
    return rows
  }

  static func save(_ skills: [SkillPlaybook]) {
    let dir = url().deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let data = try? JSONEncoder().encode(skills) else { return }
    try? data.write(to: url(), options: .atomic)
  }

  static func matchRun(in text: String, skills: [SkillPlaybook]) -> SkillPlaybook? {
    let folded = text.lowercased()
    for skill in skills {
      let name = skill.name.lowercased()
      guard !name.isEmpty else { continue }
      if folded.contains("run the \(name) skill") { return skill }
      if folded.contains("run skill \(name)") { return skill }
      if folded.contains("use the \(name) skill") { return skill }
      if folded.contains("run \(name) skill") { return skill }
    }
    return nil
  }

  private static func url() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Arthur", isDirectory: true)
      .appendingPathComponent("skills.json")
  }
}
