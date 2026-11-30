import Foundation

@MainActor
extension AppModel {
  func loadSkills() {
    skills = SkillsStore.load()
  }

  func upsertSkill(_ skill: SkillPlaybook) {
    if let idx = skills.firstIndex(where: { $0.id == skill.id }) {
      skills[idx] = skill
    } else {
      skills.append(skill)
    }
    SkillsStore.save(skills)
    skillsStatus = "Saved."
  }

  func removeSkill(_ id: String) {
    skills.removeAll { $0.id == id }
    if stagedSkill?.id == id { stagedSkill = nil }
    SkillsStore.save(skills)
    skillsStatus = "Removed."
  }

  func stageSkill(_ skill: SkillPlaybook) {
    stagedSkill = skill
    skillsStatus = "“\(skill.name)” ready for the next turn."
  }

  func applySkillIfRequested(in text: String) {
    if let match = SkillsStore.matchRun(in: text, skills: skills) {
      stagedSkill = match
    }
  }
}
