#if !os(macOS)
import Foundation
import SwiftUI

extension View {
  /// Tooltip text. On iPhone and iPad this is the accessibility hint.
  func help(_ text: String) -> some View {
    accessibilityHint(text)
  }
}

/// iPhone and iPad have no menu-bar droplet. The shared desk still calls this.
final class DeskAccessory {
  static let shared = DeskAccessory()
  private(set) var usingInputMonitoringFallback = false

  func attach(model: AppModel, openWindow: @escaping () -> Void) {}
  func detach() {}
  func revealMainWindow() {}
  func registerHotkey(_ hotkey: PTTHotkey) {}
  func dismissDroplet() -> Bool { false }
}

/// Hold the mic button. There is no global shortcut on iPhone or iPad.
struct PTTHotkey: Hashable, Identifiable {
  var keyCode: UInt16
  var modifierFlags: UInt

  var id: String { "\(keyCode)-\(modifierFlags)" }

  static let optionSpace = PTTHotkey(keyCode: 49, modifierFlags: 0)
  static let presets: [PTTHotkey] = [.optionSpace]

  var display: String { "Hold" }

  static func load() -> PTTHotkey { .optionSpace }
  func persist() {}
}

enum FrontDesk {
  static var trusted: Bool { false }
  static func prompt() {}
  static func sources() -> [DeskContext.Source] { [] }
}

enum ScreenLook {
  static var allowed: Bool { false }
  static func requestAccess() {}
  static func capture() async -> DeskContext.Image? { nil }
}

enum LookChrome {
  static func show() {}
  static func hide() {}
}

enum MacDesk {
  struct WriteCard: Equatable {
    var id: String
    var title: String
    var summary: String
    var tool: String
    var phase: String
  }

  static var onProposal: ((WriteCard) -> Void)?

  static func configure(toolsOn: Bool) {}

  static func remindersText() -> String {
    CalendarAgenda.unavailable("Reminders run on the Mac.")
  }

  static func finderText(query: String) -> String {
    CalendarAgenda.unavailable("Finder search runs on the Mac.")
  }

  static func contactsText(query: String) -> String {
    "unavailable. Contacts search runs on the Mac. If they ask, say you cannot look. Do not invent contacts."
  }

  static func notesText(query: String) -> String {
    "unavailable. Notes search runs on the Mac. If they ask, say you cannot look. Do not invent notes."
  }

  static func propose(tool: String, args: [String: Any]) -> String {
    CalendarAgenda.unavailable("That action runs on the Mac.")
  }

  static func resolve(id: String, granted: Bool, via: String) -> WriteCard? { nil }
}
#endif
