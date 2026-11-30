import Foundation

struct HistoryLine: Equatable {
  var id: UUID
  var text: String
  var fromYou: Bool = false
  var speakerName: String = ""
}

struct HistoryThread: Equatable {
  var id: UUID
  var title: String
  var updatedAt: Date
  var lines: [HistoryLine]
}

struct HistoryHit: Equatable, Identifiable {
  var conversationId: UUID
  var title: String
  var lineIndex: Int
  var lineId: UUID
  var snippet: String
  var updatedAt: Date
  var fromYou: Bool = false
  var speakerName: String = ""

  var id: String { "\(conversationId.uuidString)-\(lineIndex)" }
}

/// Full-text search and paging over the desk's saved conversations.
enum HistorySearch {
  static func hits(in conversations: [HistoryThread], query: String) -> [HistoryHit] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard needle.count >= 2 else { return [] }
    var out: [HistoryHit] = []
    for item in conversations {
      for (index, line) in item.lines.enumerated() {
        guard line.text.range(of: needle, options: String.CompareOptions.caseInsensitive) != nil else { continue }
        out.append(HistoryHit(
          conversationId: item.id,
          title: item.title,
          lineIndex: index,
          lineId: line.id,
          snippet: snippet(line.text),
          updatedAt: item.updatedAt,
          fromYou: line.fromYou,
          speakerName: line.speakerName
        ))
        if out.count == 40 { break }
      }
      if out.count == 40 { break }
    }
    return out.sorted { $0.updatedAt > $1.updatedAt }
  }

  /// How many lines from the end to keep on screen so `focusIndex` is included.
  static func shownCount(total: Int, focusIndex: Int?) -> Int {
    let page = DiscussionLimits.visibleLineCap
    guard total > page else { return total }
    guard let focusIndex, focusIndex >= 0, focusIndex < total else { return page }
    let fromEnd = total - focusIndex
    let pages = max(1, (fromEnd + page - 1) / page)
    return min(total, pages * page)
  }

  private static func snippet(_ text: String) -> String {
    let flat = text
      .replacingOccurrences(of: "\n", with: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if flat.count <= 90 { return flat }
    return String(flat.prefix(89)) + "…"
  }
}

struct RecallLine: Equatable {
  var fromYou: Bool
  var speakerName: String
  var text: String
}

struct RecallThread: Equatable {
  var id: UUID
  var title: String
  var updatedAt: Date
  var lines: [RecallLine]
}

/// Text Arthur reads when a turn needs a saved thread other than the open one.
enum ConversationRecall {
  static let unavailable = "unavailable. Other conversations are not on this Mac. If they ask, say you cannot look them up. Do not invent a conversation."
  static let searchPreamble = "Other saved conversations. The open one is omitted. Speak the substance. Do not mention ids or that you looked this up. Do not invent lines."
  static let readPreamble = "Saved conversation. Speak the substance. Do not mention ids or that you looked this up. Do not invent lines that are not here."

  static func search(
    in threads: [RecallThread],
    activeId: UUID?,
    query: String,
    timeZone: TimeZone = .current
  ) -> String {
    let others = threads
      .filter { $0.id != activeId }
      .sorted { $0.updatedAt > $1.updatedAt }
    if others.isEmpty {
      return "There are no other saved conversations. If it is not already in this conversation, say you cannot find it. Do not invent lines."
    }
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if needle.count < 2 {
      return list(others, timeZone: timeZone)
    }
    let hits = others.filter { matches($0, needle: needle) }
    if hits.isEmpty {
      return "Nothing matches in another conversation. The open one is omitted. If it is not already in this conversation, say you cannot find it. Do not invent lines."
    }
    var lines = [searchPreamble, ""]
    for item in hits.prefix(6) {
      lines.append(heading(item, timeZone: timeZone))
      lines.append(contentsOf: searchLines(item, needle: needle))
      lines.append("")
    }
    if hits.count > 6 {
      lines.append("More conversations match. Narrow the words.")
    }
    return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
  }

  static func read(
    in threads: [RecallThread],
    activeId: UUID?,
    query: String,
    timeZone: TimeZone = .current
  ) -> String {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if needle.count < 2 {
      return "Say which conversation. Pass a title or an id from conversations.search."
    }
    if looksLikeId(needle) {
      return resolve(threads.filter { idMatches($0.id, needle) }, activeId: activeId, timeZone: timeZone)
    }
    let exact = threads.filter { normalized($0.title) == normalized(needle) }
    if !exact.isEmpty {
      return resolve(exact, activeId: activeId, timeZone: timeZone)
    }
    let partial = threads.filter { contains(normalized($0.title), needle: normalized(needle)) }
    return resolve(partial, activeId: activeId, timeZone: timeZone)
  }

  private static func list(_ threads: [RecallThread], timeZone: TimeZone) -> String {
    var lines = [searchPreamble, ""]
    for item in threads.prefix(12) {
      lines.append(heading(item, timeZone: timeZone))
      let renderedLines = item.lines.compactMap { rendered($0) }
      if let hint = renderedLines.first(where: { !$0.hasPrefix("Arthur:") }) ?? renderedLines.first {
        lines.append(hint)
      }
      lines.append("")
    }
    if threads.count > 12 {
      lines.append("Older conversations omitted.")
    }
    return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
  }

  private static func resolve(_ hits: [RecallThread], activeId: UUID?, timeZone: TimeZone) -> String {
    let others = hits.filter { $0.id != activeId }.sorted { $0.updatedAt > $1.updatedAt }
    if others.count == 1 { return transcript(others[0], timeZone: timeZone) }
    if others.count > 1 {
      var lines = ["Several conversations match. Pass an id."]
      for item in others.prefix(8) {
        lines.append("- \(flat(item.title, limit: 80)) id: \(item.id.uuidString)")
      }
      return lines.joined(separator: "\n")
    }
    if hits.contains(where: { $0.id == activeId }) {
      return "That is the open conversation. You already have it. Answer from this conversation. Do not invent lines."
    }
    return "Nothing matches. Say you cannot find that conversation. Do not invent lines."
  }

  private static func transcript(_ item: RecallThread, timeZone: TimeZone) -> String {
    let renderedLines = item.lines.compactMap { rendered($0) }
    let kept = tail(renderedLines)
    var lines = [readPreamble, heading(item, timeZone: timeZone)]
    if kept.omitted { lines.append("Earlier lines omitted.") }
    if kept.lines.isEmpty {
      lines.append("(no lines)")
    } else {
      lines.append(contentsOf: kept.lines)
    }
    return lines.joined(separator: "\n")
  }

  private static func searchLines(_ item: RecallThread, needle: String) -> [String] {
    let renderedLines = item.lines.compactMap { rendered($0) }
    let matched = renderedLines.filter { contains($0, needle: needle) }
    if !matched.isEmpty { return Array(matched.prefix(2)) }
    if let first = renderedLines.first { return [first] }
    return ["(no lines)"]
  }

  private static func matches(_ item: RecallThread, needle: String) -> Bool {
    if looksLikeId(needle) { return idMatches(item.id, needle) }
    if contains(item.title, needle: needle) { return true }
    return item.lines.contains { contains($0.text, needle: needle) }
  }

  private static func heading(_ item: RecallThread, timeZone: TimeZone) -> String {
    "\(flat(item.title, limit: 80))\nid: \(item.id.uuidString)\nupdated: \(day(item.updatedAt, timeZone: timeZone))"
  }

  private static func rendered(_ line: RecallLine) -> String? {
    let text = flat(line.text, limit: 600)
    if text.isEmpty || text == "PREFIX WARM" { return nil }
    return "\(who(line)): \(text)"
  }

  private static func who(_ line: RecallLine) -> String {
    ConversationList.speaker(fromYou: line.fromYou, speakerName: flat(line.speakerName, limit: 40))
  }

  private static func tail(_ lines: [String]) -> (lines: [String], omitted: Bool) {
    var kept: [String] = []
    var count = 0
    for line in lines.reversed() {
      if kept.count == 40 || count + line.count > 3500 { return (Array(kept.reversed()), true) }
      kept.append(line)
      count += line.count + 1
    }
    return (lines, false)
  }

  private static func day(_ date: Date, timeZone: TimeZone) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }

  private static func looksLikeId(_ query: String) -> Bool {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count >= 8 else { return false }
    let hex = CharacterSet(charactersIn: "0123456789abcdefABCDEF")
    let letters = CharacterSet(charactersIn: "abcdefABCDEF")
    var digits = 0
    var sawLetter = false
    for scalar in trimmed.unicodeScalars {
      if hex.contains(scalar) {
        digits += 1
        if letters.contains(scalar) { sawLetter = true }
      } else if scalar != "-" {
        return false
      }
    }
    // A date such as 2023-11-14 is all digits. Ids always carry a hex letter.
    return digits >= 8 && sawLetter
  }

  private static func idMatches(_ id: UUID, _ query: String) -> Bool {
    let compactId = id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    let compactQuery = query.replacingOccurrences(of: "-", with: "").lowercased()
    return compactQuery.count >= 8 && compactId.hasPrefix(compactQuery)
  }

  private static func contains(_ text: String, needle: String) -> Bool {
    text.range(of: needle, options: .caseInsensitive) != nil
  }

  private static func normalized(_ text: String) -> String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
  }

  private static func flat(_ text: String, limit: Int) -> String {
    let collapsed = text
      .replacingOccurrences(of: "\n", with: " ")
      .split(whereSeparator: \.isWhitespace)
      .joined(separator: " ")
    if collapsed.count <= limit { return collapsed }
    return String(collapsed.prefix(limit - 1)) + "…"
  }
}
