import Foundation

/// How freely Arthur may start things without being asked.
enum InitiativePreference: String, CaseIterable, Identifiable {
  case off
  case quiet
  case normal

  var id: String { rawValue }

  var settingsLabel: String {
    switch self {
    case .off: return "Off"
    case .quiet: return "Quiet"
    case .normal: return "Normal"
    }
  }
}
