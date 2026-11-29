import Foundation

struct CalendarEventSnapshot: Equatable {
  var title: String
  var start: Date
  var end: Date
  var allDay: Bool
  var calendar: String
}

/// Spoken-adjacent calendar text. The model reads this privately and answers
/// in Arthur's voice. It is not shown in the transcript.
enum CalendarAgenda {
  static func unavailable(_ reason: String) -> String {
    "unavailable. \(reason) If they ask about their schedule, say you cannot see the calendar. Do not invent events."
  }

  static func describe(
    now: Date,
    timeZone: TimeZone,
    events: [CalendarEventSnapshot],
    day: String = ""
  ) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let today = calendar.startOfDay(for: now)
    let asked = day.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    var lines: [String] = []
    lines.append("Time zone \(timeZone.identifier). Today is \(weekday(today, calendar: calendar)).")

    let offsets = dayOffsets(asked, today: today, calendar: calendar)
    if offsets == nil {
      lines.append("Only the next seven days are on this Mac.")
      return lines.joined(separator: "\n")
    }

    for offset in offsets ?? [] {
      guard let start = calendar.date(byAdding: .day, value: offset, to: today),
            let end = calendar.date(byAdding: .day, value: 1, to: start)
      else { continue }
      let slice = overlapping(events, start: start, end: end)
      if offset == 0 {
        lines.append(todayStatus(now: now, events: slice, calendar: calendar))
      }
      lines.append("\(dayLabel(offset, date: start, calendar: calendar)):")
      lines.append(contentsOf: list(slice, calendar: calendar))
    }
    return lines.joined(separator: "\n")
  }

  /// One sentence for the morning briefing. Empty when nothing timed is left.
  static func nextSpoken(
    now: Date,
    timeZone: TimeZone,
    events: [CalendarEventSnapshot]
  ) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let upcoming = events
      .filter { !$0.allDay && $0.end > now }
      .sorted { $0.start < $1.start }
    guard let next = upcoming.first else { return "" }
    let name = clip(next.title)
    if next.start <= now { return "In \(name)." }
    return "\(name) at \(clock(next.start, calendar: calendar))."
  }

  private static func dayOffsets(_ asked: String, today: Date, calendar: Calendar) -> [Int]? {
    if asked.isEmpty || asked == "both" { return [0, 1] }
    if asked == "today" { return [0] }
    if asked == "tomorrow" { return [1] }
    if asked == "week" { return Array(0..<7) }
    let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    guard let wanted = names.firstIndex(of: asked) else { return nil }
    let current = calendar.component(.weekday, from: today) - 1
    let delta = (wanted - current + 7) % 7
    return [delta]
  }

  private static func dayLabel(_ offset: Int, date: Date, calendar: Calendar) -> String {
    if offset == 0 { return "Today" }
    if offset == 1 { return "Tomorrow" }
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "EEEE"
    return formatter.string(from: date)
  }

  private static func overlapping(
    _ events: [CalendarEventSnapshot],
    start: Date,
    end: Date
  ) -> [CalendarEventSnapshot] {
    events
      .filter { $0.start < end && $0.end > start }
      .sorted { $0.start < $1.start }
  }

  private static func todayStatus(
    now: Date,
    events: [CalendarEventSnapshot],
    calendar: Calendar
  ) -> String {
    let timed = events.filter { !$0.allDay }
    if let current = timed.first(where: { $0.start <= now && $0.end > now }) {
      return "In \(clip(current.title)) until \(clock(current.end, calendar: calendar))."
    }
    if let next = timed.first(where: { $0.start > now }) {
      return "Next: \(clip(next.title)) at \(clock(next.start, calendar: calendar)). Free until then."
    }
    if timed.isEmpty && events.allSatisfy(\.allDay) {
      return events.isEmpty ? "Nothing scheduled today." : "Only all-day events today."
    }
    return "Nothing else today."
  }

  private static func list(_ events: [CalendarEventSnapshot], calendar: Calendar) -> [String] {
    if events.isEmpty { return ["- Nothing scheduled."] }
    let shown = events.prefix(12)
    var lines = shown.map { event -> String in
      let name = clip(event.title)
      let where_ = event.calendar.isEmpty ? "" : " (\(clip(event.calendar)))"
      if event.allDay { return "- All day \(name)\(where_)" }
      return "- \(clock(event.start, calendar: calendar)) to \(clock(event.end, calendar: calendar)) \(name)\(where_)"
    }
    if events.count > shown.count {
      lines.append("- \(events.count - shown.count) more.")
    }
    return lines
  }

  private static func weekday(_ date: Date, calendar: Calendar) -> String {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "EEEE d MMMM yyyy"
    return formatter.string(from: date)
  }

  private static func clock(_ date: Date, calendar: Calendar) -> String {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "h:mm a"
    return formatter.string(from: date)
  }

  private static func clip(_ text: String) -> String {
    let flat = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    if flat.count <= 80 { return flat.isEmpty ? "Busy" : flat }
    return String(flat.prefix(79)) + "…"
  }
}

struct DeskContext: Equatable {
  struct Source: Equatable {
    var name: String
    var text: String
  }

  struct Image: Equatable {
    var mediaType: String
    var data: String
  }

  var sources: [Source]
  var images: [Image] = []

  var isEmpty: Bool { sources.isEmpty && images.isEmpty }

  var wire: [String: Any] {
    var object: [String: Any] = [
      "sources": sources.map { ["name": $0.name, "text": $0.text] },
    ]
    if !images.isEmpty {
      object["images"] = images.map { ["media_type": $0.mediaType, "data": $0.data] }
    }
    return object
  }

  static func calendar(_ text: String) -> DeskContext {
    DeskContext(sources: [Source(name: "calendar", text: text)])
  }
}
