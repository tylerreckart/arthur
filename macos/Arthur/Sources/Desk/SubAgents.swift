import Foundation

struct SubAgent: Equatable, Identifiable {
  var id: String
  var name: String
  var role: String
  var goal: String
  var model: String
  var brevity: String
  var capabilities: [String]
  var rules: [String]
  /// Catalog JSON without server timestamps, so a save does not drop fields
  /// the editor does not show.
  var preserved: Data
}

struct SubAgentDraft: Equatable {
  var id = ""
  var name = ""
  var role = "Specialist"
  var goal = ""
  var model = SubAgentLibrary.defaultModel
  var brevity = "lite"
  var capabilities = ["/search", "/fetch", "/read"]
  var rulesText = ""

  var rules: [String] {
    rulesText
      .split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }

  var problem: String? {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let role = role.trimmingCharacters(in: .whitespacesAndNewlines)
    let goal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
    let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
    let id = id.trimmingCharacters(in: .whitespacesAndNewlines)
    if name.isEmpty { return "Give them a name." }
    if role.isEmpty { return "Give them a role." }
    if goal.isEmpty { return "Say what they do." }
    if model.isEmpty { return "Choose a model." }
    if SubAgentLibrary.isReservedID(id) { return "That id belongs to Arthur." }
    if !SubAgentLibrary.isCatalogID(id) {
      return "Use letters, numbers, and dashes, up to 64 characters."
    }
    return nil
  }

  static func editing(_ agent: SubAgent) -> SubAgentDraft {
    var draft = SubAgentDraft()
    draft.id = agent.id
    draft.name = agent.name
    draft.role = agent.role
    draft.goal = agent.goal
    draft.model = agent.model
    draft.brevity = SubAgentLibrary.normalizedBrevity(agent.brevity)
    draft.capabilities = agent.capabilities.filter { SubAgentLibrary.knownCapabilities.contains($0) }
    draft.rulesText = agent.rules.joined(separator: "\n")
    return draft
  }
}

struct SubAgentCapability: Equatable, Identifiable {
  var tool: String
  var label: String
  var id: String { tool }
}

struct SubAgentBrevity: Equatable, Identifiable {
  var id: String
  var label: String
}

enum SubAgentLibrary {
  static let defaultModel = "z-ai/glm-5.3"
  static func isReservedID(_ id: String) -> Bool {
    let folded = id.lowercased()
    return folded == "arthur" || folded == "index"
  }
  static let capabilityChoices: [SubAgentCapability] = [
    SubAgentCapability(tool: "/search", label: "Search"),
    SubAgentCapability(tool: "/fetch", label: "Open a page"),
    SubAgentCapability(tool: "/browse", label: "Browse"),
    SubAgentCapability(tool: "/read", label: "Read files"),
    SubAgentCapability(tool: "/list", label: "List files"),
    SubAgentCapability(tool: "/map", label: "Map a folder"),
    SubAgentCapability(tool: "/exec", label: "Run a command"),
    SubAgentCapability(tool: "/write", label: "Write a file"),
    SubAgentCapability(tool: "/mem", label: "Memory"),
  ]
  static let knownCapabilities = Set(capabilityChoices.map(\.tool))
  static let brevityChoices: [SubAgentBrevity] = [
    SubAgentBrevity(id: "lite", label: "Short"),
    SubAgentBrevity(id: "full", label: "A full answer"),
    SubAgentBrevity(id: "ultra", label: "As short as possible"),
  ]

  static func isCatalogID(_ id: String) -> Bool {
    guard !id.isEmpty, id.count <= 64 else { return false }
    return id.unicodeScalars.allSatisfy { scalar in
      guard scalar.value < 128 else { return false }
      let c = Character(scalar)
      return c.isLetter || c.isNumber || c == "_" || c == "-"
    }
  }

  static func isWritableID(_ id: String) -> Bool {
    isCatalogID(id) && !isReservedID(id)
  }

  static func normalizedBrevity(_ raw: String?) -> String {
    switch raw {
    case "lite", "ultra": return raw ?? "lite"
    default: return "full"
    }
  }

  static func list(from data: Data) -> [SubAgent] {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let rows = json["agents"] as? [[String: Any]]
    else { return [] }
    return rows.compactMap(agent(from:))
  }

  static func models(from data: Data) -> [String] {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let rows = json["models"] as? [[String: Any]]
    else { return [] }
    var seen = Set<String>()
    var ids: [String] = []
    for row in rows {
      guard let id = row["id"] as? String else { continue }
      let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
      ids.append(trimmed)
    }
    return ids
  }

  static func suggestID(name: String, taken: Set<String>) -> String {
    var base = slug(name)
    if base.isEmpty { base = "specialist" }
    if base.count > 60 {
      base = String(base.prefix(60))
      while base.hasSuffix("-") { base.removeLast() }
      if base.isEmpty { base = "specialist" }
    }
    var candidate = base
    var n = 2
    while !isWritableID(candidate) || taken.contains(candidate) {
      candidate = "\(base)-\(n)"
      n += 1
      if n > 1000 { return "specialist-\(n)" }
    }
    return candidate
  }

  static func constitutionData(existing: Data?, draft: SubAgentDraft) -> Data? {
    var object: [String: Any] = [:]
    if let existing,
       let parsed = try? JSONSerialization.jsonObject(with: existing) as? [String: Any] {
      object = parsed
    }
    object.removeValue(forKey: "created_at")
    object.removeValue(forKey: "updated_at")
    let id = draft.id.trimmingCharacters(in: .whitespacesAndNewlines)
    object["id"] = id
    object["name"] = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    object["role"] = draft.role.trimmingCharacters(in: .whitespacesAndNewlines)
    object["goal"] = draft.goal.trimmingCharacters(in: .whitespacesAndNewlines)
    object["model"] = draft.model.trimmingCharacters(in: .whitespacesAndNewlines)
    object["brevity"] = normalizedBrevity(draft.brevity)
    let extras = stringList(object["capabilities"]).filter { !knownCapabilities.contains($0) }
    var ordered: [String] = []
    for choice in capabilityChoices where draft.capabilities.contains(choice.tool) {
      ordered.append(choice.tool)
    }
    for extra in extras where !ordered.contains(extra) {
      ordered.append(extra)
    }
    object["capabilities"] = ordered
    object["rules"] = draft.rules
    let mode = object["mode"] as? String
    if mode == nil || mode?.isEmpty == true {
      object["mode"] = "standard"
    }
    return try? JSONSerialization.data(withJSONObject: object)
  }

  static func errorMessage(from data: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let error = json["error"] as? String
    else { return nil }
    let trimmed = error.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if trimmed.count > 240 { return String(trimmed.prefix(240)) }
    return trimmed
  }

  private static func agent(from row: [String: Any]) -> SubAgent? {
    guard let id = row["id"] as? String, isWritableID(id) else { return nil }
    var preserved = row
    preserved.removeValue(forKey: "created_at")
    preserved.removeValue(forKey: "updated_at")
    guard let data = try? JSONSerialization.data(withJSONObject: preserved) else { return nil }
    let name = (row["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return SubAgent(
      id: id,
      name: name.isEmpty ? id : name,
      role: row["role"] as? String ?? "",
      goal: row["goal"] as? String ?? "",
      model: row["model"] as? String ?? "",
      brevity: normalizedBrevity(row["brevity"] as? String),
      capabilities: stringList(row["capabilities"]),
      rules: stringList(row["rules"]),
      preserved: data
    )
  }

  private static func stringList(_ value: Any?) -> [String] {
    guard let rows = value as? [Any] else { return [] }
    return rows.compactMap { $0 as? String }
  }

  private static func slug(_ name: String) -> String {
    var slug = ""
    var dash = false
    for scalar in name.lowercased().unicodeScalars {
      let asciiLetter = scalar.value < 128 && Character(scalar).isLetter
      let asciiNumber = scalar.value < 128 && Character(scalar).isNumber
      if asciiLetter || asciiNumber {
        slug.unicodeScalars.append(scalar)
        dash = false
      } else if !slug.isEmpty, !dash {
        slug.append("-")
        dash = true
      }
    }
    while slug.hasSuffix("-") { slug.removeLast() }
    return slug
  }
}
