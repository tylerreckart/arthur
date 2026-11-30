import SwiftUI

enum SubAgentRoute: Hashable {
  case create
  case edit(String)
}

struct SubAgentDesk: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var path = NavigationPath()
  @State private var confirmRemove: SubAgent?

  var body: some View {
    @Bindable var model = model
    NavigationStack(path: $path) {
      Form {
        if !model.subAgentStatus.isEmpty {
          Section {
            HStack {
              Text(model.subAgentStatus).font(.callout).foregroundStyle(Color.secondary)
              Spacer()
              Button("Dismiss") { model.subAgentStatus = "" }.font(.caption.weight(.semibold))
            }
          }
        }
        if let failure = model.subAgentLoadState.failureMessage {
          Section {
            VStack(alignment: .leading, spacing: 8) {
              Label(failure, systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(ArthurTheme.error)
              Button("Retry") { model.loadSubAgents() }
                .accessibilityLabel("Retry loading sub agents")
            }
          }
        } else if model.subAgentLoadState.isLoading, model.subAgents.isEmpty {
          Section {
            HStack(spacing: 8) {
              ProgressView().controlSize(.small)
              Text("Loading…").foregroundStyle(Color.secondary)
            }
          }
        }
        Section {
          if model.subAgentLoadState == .loaded, model.subAgents.isEmpty {
            Text("No specialists yet")
              .foregroundStyle(Color.secondary)
          }
          ForEach(model.subAgents) { agent in
            DeskFlow {
              NavigationLink(value: SubAgentRoute.edit(agent.id)) {
                VStack(alignment: .leading, spacing: 2) {
                  Text(agent.name)
                  Text(subtitle(agent))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                  if !agent.goal.isEmpty {
                    Text(agent.goal)
                      .font(.subheadline)
                      .foregroundStyle(.secondary)
                      .lineLimit(3)
                  }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
              }
              Button("Remove") { confirmRemove = agent }
                .buttonStyle(.borderless)
                .frame(minHeight: DeskMeasure.minimumHit, alignment: .leading)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
          }
          NavigationLink("Add a specialist", value: SubAgentRoute.create)
        } header: {
          Text("Sub agents")
        } footer: {
          Text("Arthur can hand one of these a task, or several at once. He answers in his own voice. A change shows up on the next turn.")
        }
      }
      .formStyle(.grouped)
      .navigationTitle("Sub agents")
      .navigationDestination(for: SubAgentRoute.self) { route in
        SubAgentEditor(route: route) {
          if !path.isEmpty { path.removeLast() }
        }
      }
      .toolbar {
        if path.isEmpty {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
          }
        }
      }
      .confirmationDialog(
        "Remove \(confirmRemove?.name ?? "this specialist")?",
        isPresented: Binding(
          get: { confirmRemove != nil },
          set: { if !$0 { confirmRemove = nil } }
        ),
        presenting: confirmRemove
      ) { agent in
        Button("Remove", role: .destructive) {
          let id = agent.id
          confirmRemove = nil
          Task {
            if let problem = await model.removeSubAgent(id) {
              model.subAgentStatus = problem
            }
          }
        }
      } message: { agent in
        Text("Arthur will stop calling \(agent.id).")
      }
      .onAppear { model.loadSubAgents() }
    }
    #if os(macOS)
    .frame(minWidth: 520, minHeight: 560)
    #endif
  }

  private func subtitle(_ agent: SubAgent) -> String {
    if agent.role.isEmpty { return agent.id }
    return "\(agent.role) · \(agent.id)"
  }
}

private struct SubAgentEditor: View {
  @Environment(AppModel.self) private var model
  var route: SubAgentRoute
  var onSaved: () -> Void
  @State private var draft = SubAgentDraft()
  @State private var idTouched = false
  @State private var localError = ""
  @State private var saving = false

  private var existing: SubAgent? {
    guard case .edit(let id) = route else { return nil }
    return model.subAgents.first { $0.id == id }
  }

  var body: some View {
    Form {
      if !localError.isEmpty {
        Section {
          Text(localError).foregroundStyle(ArthurTheme.error)
        }
      }
      Section {
        TextField("Name", text: $draft.name)
        if existing == nil {
          TextField("Id", text: idField)
            .font(.system(.body, design: .monospaced))
        } else {
          LabeledContent("Id") {
            Text(draft.id)
              .font(.system(.body, design: .monospaced))
              .foregroundStyle(.secondary)
          }
        }
        TextField("Role", text: $draft.role)
        TextField("What they do", text: $draft.goal, axis: .vertical)
          .lineLimit(2...5)
      } footer: {
        Text("Arthur calls the id. Letters, numbers, and dashes. The id stays once you save.")
      }
      Section {
        if !modelChoices.isEmpty {
          Picker("Model", selection: $draft.model) {
            ForEach(modelChoices, id: \.self) { modelID in
              Text(modelID).tag(modelID)
            }
          }
        }
        TextField("Model", text: $draft.model)
          .font(.system(.body, design: .monospaced))
        Picker("Length", selection: $draft.brevity) {
          ForEach(SubAgentLibrary.brevityChoices) { choice in
            Text(choice.label).tag(choice.id)
          }
        }
      }
      Section {
        ForEach(SubAgentLibrary.capabilityChoices) { choice in
          Toggle(choice.label, isOn: capabilityBinding(choice.tool))
        }
        if !extraCapabilities.isEmpty {
          Text("Also keeps \(extraCapabilities.joined(separator: ", "))")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      } header: {
        Text("Tools")
      }
      Section {
        TextField("Rules", text: $draft.rulesText, axis: .vertical)
          .lineLimit(3...8)
      } header: {
        Text("Rules")
      } footer: {
        Text("One line each. Leave this empty unless they need a constraint.")
      }
    }
    .formStyle(.grouped)
    .navigationTitle(title)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button("Save") { save() }
          .disabled(saving)
      }
    }
    .onAppear(perform: loadDraft)
    .onChange(of: draft.name) { _, name in
      guard existing == nil, !idTouched else { return }
      let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
      let next = trimmed.isEmpty
        ? ""
        : SubAgentLibrary.suggestID(name: trimmed, taken: Set(model.subAgents.map(\.id)))
      if draft.id != next { draft.id = next }
    }
    .onChange(of: model.subAgentModels) { _, models in
      guard existing == nil, let first = models.first else { return }
      if draft.model.isEmpty || draft.model == SubAgentLibrary.defaultModel {
        draft.model = first
      }
    }
  }

  private var idField: Binding<String> {
    Binding(
      get: { draft.id },
      set: { newValue in
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let suggested = trimmed.isEmpty
          ? ""
          : SubAgentLibrary.suggestID(name: trimmed, taken: Set(model.subAgents.map(\.id)))
        idTouched = newValue != suggested
        draft.id = newValue
      }
    )
  }

  private var title: String {
    if existing == nil { return "New specialist" }
    let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    return name.isEmpty ? "Specialist" : name
  }

  private var modelChoices: [String] {
    var choices = model.subAgentModels
    let current = draft.model.trimmingCharacters(in: .whitespacesAndNewlines)
    if !current.isEmpty, !choices.contains(current) {
      choices.insert(current, at: 0)
    }
    return choices
  }

  private var extraCapabilities: [String] {
    guard let existing else { return [] }
    return existing.capabilities.filter { !SubAgentLibrary.knownCapabilities.contains($0) }
  }

  private func capabilityBinding(_ tool: String) -> Binding<Bool> {
    Binding(
      get: { draft.capabilities.contains(tool) },
      set: { on in
        if on {
          if !draft.capabilities.contains(tool) { draft.capabilities.append(tool) }
        } else {
          draft.capabilities.removeAll { $0 == tool }
        }
      }
    )
  }

  private func loadDraft() {
    if let existing {
      draft = .editing(existing)
      idTouched = true
    } else if draft.name.isEmpty, draft.id.isEmpty {
      draft = SubAgentDraft()
      if let first = model.subAgentModels.first, draft.model == SubAgentLibrary.defaultModel {
        draft.model = first
      }
    }
  }

  private func save() {
    if let problem = draft.problem {
      localError = problem
      return
    }
    localError = ""
    saving = true
    let snapshot = draft
    let current = existing
    Task {
      let problem = await model.saveSubAgent(draft: snapshot, existing: current)
      saving = false
      if let problem {
        localError = problem
      } else {
        onSaved()
      }
    }
  }
}

#if DEBUG
#Preview("Sub agents · empty") {
  let model = AppModel.previewCanvas()
  model.subAgentLoadState = .loaded
  return SubAgentDesk().environment(model).frame(width: 560, height: 640)
}

#Preview("Sub agents · populated") {
  let model = AppModel.previewCanvas()
  model.subAgentLoadState = .loaded
  model.subAgents = [
    SubAgent(
      id: "researcher",
      name: "Researcher",
      role: "Research",
      goal: "Answer one factual question.",
      model: "z-ai/glm-5.3",
      brevity: "lite",
      capabilities: ["/search", "/fetch", "/read"],
      rules: [],
      preserved: Data("{}".utf8)
    )
  ]
  return SubAgentDesk().environment(model).frame(width: 560, height: 640)
}
#endif
