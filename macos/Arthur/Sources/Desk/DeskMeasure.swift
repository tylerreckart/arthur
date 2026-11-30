import SwiftUI

/// Phone is a compact width. Pad is a regular width: iPad, or the Mac window.
enum DeskSpan: Equatable {
  case phone
  case pad
}

/// Layout decisions shared by every desk surface.
/// Views ask this instead of inventing a width, a hit size, or a date string.
enum DeskMeasure {
  /// Apple's minimum control size on a phone.
  static let minimumHit: CGFloat = 44
  static let regularHit: CGFloat = 28

  static func span(compact: Bool) -> DeskSpan {
    compact ? .phone : .pad
  }

  /// A phone stacks fields and actions. A regular width keeps them on one row.
  static func stacks(_ span: DeskSpan) -> Bool {
    span == .phone
  }

  static func hit(_ span: DeskSpan) -> CGFloat {
    span == .phone ? minimumHit : regularHit
  }

  static func contentInset(_ span: DeskSpan) -> CGFloat {
    span == .phone ? 16 : 22
  }

  /// Choosing a conversation on a phone replaces the list. A regular width keeps both.
  static func opensConversationAlone(_ span: DeskSpan) -> Bool {
    span == .phone
  }
}

/// One stored line, before a row shortens it for display.
struct ConversationVoice: Equatable {
  var fromYou: Bool
  var speakerName: String
  var text: String
}

/// What a conversation row says. The list, search, and VoiceOver all read this.
struct ConversationRowFacts: Equatable {
  var title: String
  var preview: String
  var stamp: String
  var open: Bool
  var accessibilityLabel: String
}

enum ConversationList {
  static let nothingYet = "Nothing yet"

  static func facts(
    title: String,
    lines: [ConversationVoice],
    updatedAt: Date,
    open: Bool,
    now: Date = .now,
    calendar: Calendar = .current,
    locale: Locale = .current
  ) -> ConversationRowFacts {
    let preview = preview(of: lines)
    let stamp = stamp(updatedAt, now: now, calendar: calendar, locale: locale)
    return ConversationRowFacts(
      title: title,
      preview: preview,
      stamp: stamp,
      open: open,
      accessibilityLabel: accessibilityLabel(title: title, preview: preview, stamp: stamp, open: open)
    )
  }

  static func preview(of lines: [ConversationVoice]) -> String {
    for line in lines.reversed() {
      if let spoken = spoken(line.text, fromYou: line.fromYou, speakerName: line.speakerName) {
        return spoken
      }
    }
    return nothingYet
  }

  /// The same name the transcript shows above a bubble.
  static func speaker(fromYou: Bool, speakerName: String) -> String {
    if !fromYou { return "Arthur" }
    let name = speakerName.trimmingCharacters(in: .whitespacesAndNewlines)
    return name.isEmpty ? "You" : name
  }

  static func spoken(_ text: String, fromYou: Bool, speakerName: String) -> String? {
    let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard !flat.isEmpty else { return nil }
    return "\(speaker(fromYou: fromYou, speakerName: speakerName)): \(flat)"
  }

  static func accessibilityLabel(title: String, preview: String, stamp: String, open: Bool) -> String {
    var label = "\(title), \(preview), \(stamp)"
    if open { label += ", Open" }
    return label
  }

  /// Today is a time, yesterday is Yesterday, the past week is the weekday,
  /// this year is the month and day, and another year includes the year.
  static func stamp(
    _ date: Date,
    now: Date = .now,
    calendar: Calendar = .current,
    locale: Locale = .current
  ) -> String {
    let zone = calendar.timeZone
    if calendar.isDate(date, inSameDayAs: now) {
      return date.formatted(
        Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: zone)
      )
    }
    if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
       calendar.isDate(date, inSameDayAs: yesterday) {
      return "Yesterday"
    }
    let start = calendar.startOfDay(for: now)
    if let weekAgo = calendar.date(byAdding: .day, value: -6, to: start), date >= weekAgo {
      return date.formatted(
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: zone).weekday(.wide)
      )
    }
    let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
    var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: zone).month(.abbreviated).day()
    if !sameYear { style = style.year() }
    return date.formatted(style)
  }
}

/// Reads the width class once and hands it to a surface.
struct DeskSpanHost<Content: View>: View {
  @ViewBuilder var content: (DeskSpan) -> Content
  #if !os(macOS)
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif

  var body: some View {
    #if os(macOS)
    content(.pad)
    #else
    content(DeskMeasure.span(compact: horizontalSizeClass == .compact))
    #endif
  }
}

/// Side by side on a regular width, stacked on a phone. The actions are built once.
struct DeskFlow<Content: View>: View {
  var spacing: CGFloat = 12
  @ViewBuilder var content: () -> Content

  var body: some View {
    DeskSpanHost { span in
      let layout = DeskMeasure.stacks(span)
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
        : AnyLayout(HStackLayout(alignment: .center, spacing: spacing))
      layout {
        content()
      }
    }
  }
}
