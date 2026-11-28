import Foundation

@MainActor
extension AppModel {
  func loadSubAgents() {
    subAgentLoadState = .loading
    Task {
      let agents = await householdCall("/v1/desk/agents", method: "GET", body: nil)
      let models = await householdCall("/v1/desk/models", method: "GET", body: nil)
      if let (data, code) = agents, code == 200 {
        subAgents = SubAgentLibrary.list(from: data)
        rememberSpecialistNames(subAgents)
        subAgentLoadState = .loaded
      } else if let (data, _) = agents, let message = SubAgentLibrary.errorMessage(from: data) {
        subAgentLoadState = .failed(message)
      } else {
        subAgentLoadState = .failed("Could not reach Arthur. Check the connection, then retry.")
      }
      if let (data, code) = models, code == 200 {
        subAgentModels = SubAgentLibrary.models(from: data)
      }
    }
  }

  func saveSubAgent(draft: SubAgentDraft, existing: SubAgent?) async -> String? {
    if let problem = draft.problem { return problem }
    let id = draft.id.trimmingCharacters(in: .whitespacesAndNewlines)
    if existing == nil, subAgents.contains(where: { $0.id == id }) {
      return "That id is already in use."
    }
    guard let body = SubAgentLibrary.constitutionData(existing: existing?.preserved, draft: draft)
    else { return "Could not save that specialist." }
    let path = existing == nil ? "/v1/desk/agents" : agentPath(id)
    let method = existing == nil ? "POST" : "PATCH"
    guard let (data, code) = await householdCall(path, method: method, body: body) else {
      return "Could not reach Arthur."
    }
    guard code == 200 || code == 201 else {
      return SubAgentLibrary.errorMessage(from: data) ?? "Could not save that specialist."
    }
    subAgentStatus = "Saved. Arthur can call them on the next turn."
    loadSubAgents()
    return nil
  }

  func removeSubAgent(_ id: String) async -> String? {
    guard SubAgentLibrary.isWritableID(id) else { return "That specialist stays with Arthur." }
    guard let (data, code) = await householdCall(agentPath(id), method: "DELETE", body: nil) else {
      return "Could not reach Arthur."
    }
    guard code == 200 else {
      return SubAgentLibrary.errorMessage(from: data) ?? "Could not remove that specialist."
    }
    subAgentStatus = "Removed."
    loadSubAgents()
    return nil
  }

  func refreshSpecialistNames() {
    Task {
      guard let (data, code) = await householdCall("/v1/desk/agents", method: "GET", body: nil),
            code == 200
      else { return }
      rememberSpecialistNames(SubAgentLibrary.list(from: data))
    }
  }

  private func rememberSpecialistNames(_ agents: [SubAgent]) {
    var map: [String: String] = [:]
    for agent in agents where !agent.name.isEmpty {
      map[agent.id] = agent.name
    }
    specialistNames = map
  }

  private func agentPath(_ id: String) -> String {
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    return "/v1/desk/agents/\(encoded)"
  }
}
