import SwiftUI

struct SkillsDesk: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var editing: SkillPlaybook?
  @State private var draftName = ""
  @State private var draftWhen = ""
  @State private var draftSteps = ""
  @State private var draftBoundary = ""
  @State private var creating = false

  var body: some View {
    @Bindable var model = model
    NavigationStack {
      Form {
        if !model.skillsStatus.isEmpty {
          Section {
            HStack {
              Text(model.skillsStatus).font(.callout).foregroundStyle(Color.secondary)
              Spacer()
              Button("Dismiss") { model.skillsStatus = "" }.font(.caption.weight(.semibold))
            }
          }
        }
        Section {
          if model.skills.isEmpty {
            Text("No skills yet").foregroundStyle(Color.secondary)
          }
          ForEach(model.skills) { skill in
            VStack(alignment: .leading, spacing: 6) {
              Text(skill.name).font(.body.weight(.semibold))
              if !skill.when.isEmpty {
                Text(skill.when).font(.caption).foregroundStyle(Color.secondary)
              }
              if !skill.steps.isEmpty {
                Text(skill.steps.joined(separator: " · "))
                  .font(.caption)
                  .foregroundStyle(Color.secondary)
                  .lineLimit(2)
              }
              DeskFlow(spacing: 16) {
                Button("Run") { model.stageSkill(skill) }
                Button("Edit") { beginEdit(skill) }
                Button("Remove") { model.removeSkill(skill.id) }
              }
              .buttonStyle(.borderless)
            }.padding(.vertical, 4)
          }
          Button("Add a skill") { beginCreate() }
        } header: {
          Text("Skills")
        } footer: {
          Text("Playbooks stay on this Mac. Run attaches one into the next turn’s local context, or say “run the kitchen skill”.")
        }

        if creating || editing != nil {
          Section {
            TextField("Name", text: $draftName)
            TextField("When", text: $draftWhen)
            TextField("Steps (one per line)", text: $draftSteps, axis: .vertical)
              .lineLimit(3...8)
            TextField("Approval boundary", text: $draftBoundary)
            DeskFlow(spacing: 16) {
              Button(editing == nil ? "Save" : "Update") { saveDraft() }
                .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
              Button("Cancel") { cancelDraft() }
            }
            .buttonStyle(.borderless)
          } header: {
            Text(editing == nil ? "New skill" : "Edit skill")
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle("Skills")
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .onAppear { model.loadSkills() }
    }
    #if os(macOS)
    .frame(minWidth: 520, minHeight: 520)
    #endif
  }

  private func beginCreate() {
    editing = nil
    creating = true
    draftName = ""
    draftWhen = ""
    draftSteps = ""
    draftBoundary = ""
  }

  private func beginEdit(_ skill: SkillPlaybook) {
    editing = skill
    creating = false
    draftName = skill.name
    draftWhen = skill.when
    draftSteps = skill.steps.joined(separator: "\n")
    draftBoundary = skill.approvalBoundary
  }

  private func cancelDraft() {
    editing = nil
    creating = false
  }

  private func saveDraft() {
    let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    let steps = draftSteps
      .split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    let playbook = SkillPlaybook(
      id: editing?.id ?? UUID().uuidString.lowercased(),
      name: name,
      when: draftWhen.trimmingCharacters(in: .whitespacesAndNewlines),
      steps: steps,
      approvalBoundary: draftBoundary.trimmingCharacters(in: .whitespacesAndNewlines)
    )
    model.upsertSkill(playbook)
    cancelDraft()
  }
}

#if DEBUG
#Preview("Skills · empty") {
  SkillsDesk().environment(AppModel.previewCanvas()).frame(width: 560, height: 520)
}
#endif
