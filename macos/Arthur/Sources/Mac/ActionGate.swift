import CryptoKit
import Foundation

/// Clock phrases the model is allowed to pass to a write tool.
enum ClockPhrase {
  /// Minutes from midnight. `16:00`, `4:00 PM`, and `4pm` all parse. A bare
  /// hour without am/pm is 24-hour, so `4:00` is four in the morning.
  static func minuteOfDay(_ raw: String) -> Int? {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    text = text.replacingOccurrences(of: ".", with: "")
    text = text.replacingOccurrences(of: " ", with: "")
    guard !text.isEmpty else { return nil }
    var suffix: String?
    if text.hasSuffix("am") || text.hasSuffix("pm") {
      suffix = String(text.suffix(2))
      text = String(text.dropLast(2))
    }
    let parts = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    guard let hourRaw = Int(parts.first ?? ""), !hourRaw.description.isEmpty else { return nil }
    var hour = hourRaw
    let minute: Int
    if parts.count == 1 {
      minute = 0
    } else if parts.count == 2 || parts.count == 3, let parsed = Int(parts[1]) {
      minute = parsed
    } else {
      return nil
    }
    guard (0...59).contains(minute) else { return nil }
    if let suffix {
      guard (1...12).contains(hour) else { return nil }
      if suffix == "am" {
        if hour == 12 { hour = 0 }
      } else if hour < 12 {
        hour += 12
      }
    } else if hour > 23 {
      return nil
    }
    return hour * 60 + minute
  }
}

/// One approve / deny / undo line from the local audit trail.
struct ActionAuditEntry: Equatable, Identifiable, Sendable {
  var tool: String
  var timeRaw: String
  var time: Date?
  var result: String
  var approvedBy: String
  var argsHash: String

  var id: String { "\(timeRaw)|\(tool)|\(result)|\(approvedBy)|\(argsHash)" }

  /// Short label for the desk ledger (Approve, Deny, Undo, …).
  var outcomeLabel: String {
    switch result {
    case "done": return "Approved"
    case "dismissed": return "Denied"
    case "undone": return "Undone"
    case "pending": return "Pending"
    default:
      if result.isEmpty { return "Recorded" }
      return result.prefix(1).uppercased() + result.dropFirst()
    }
  }
}

/// Append-only local record of a write. Arguments stay a hash.
enum ActionAudit {
  static func hashArgs(_ args: [String: String]) -> String {
    let canonical = args.keys.sorted().map { "\($0)=\(args[$0] ?? "")" }.joined(separator: "\n")
    let digest = SHA256.hash(data: Data(canonical.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  static func line(
    at time: Date = Date(),
    tool: String,
    args: [String: String],
    approvedBy: String,
    result: String
  ) -> String {
    let stamp = ISO8601DateFormatter().string(from: time)
    let object: [String: String] = [
      "approved_by": approvedBy,
      "args_hash": hashArgs(args),
      "result": result,
      "time": stamp,
      "tool": tool,
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
          let text = String(data: data, encoding: .utf8)
    else { return "" }
    return text
  }

  static func append(
    tool: String,
    args: [String: String],
    approvedBy: String,
    result: String,
    to url: URL = defaultURL
  ) {
    let text = line(tool: tool, args: args, approvedBy: approvedBy, result: result)
    guard !text.isEmpty else { return }
    let path = url.path
    if !FileManager.default.fileExists(atPath: path) {
      FileManager.default.createFile(atPath: path, contents: nil)
      try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }
    guard let handle = FileHandle(forWritingAtPath: path) else { return }
    defer { try? handle.close() }
    _ = try? handle.seekToEnd()
    try? handle.write(contentsOf: Data((text + "\n").utf8))
  }

  static func parseLine(_ text: String) -> ActionAuditEntry? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty,
          let data = trimmed.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    let tool = object["tool"] as? String ?? ""
    guard !tool.isEmpty else { return nil }
    let timeRaw = object["time"] as? String ?? ""
    let result = object["result"] as? String ?? ""
    let approvedBy = object["approved_by"] as? String ?? ""
    let argsHash = object["args_hash"] as? String ?? ""
    var parsed: Date?
    if !timeRaw.isEmpty {
      parsed = ISO8601DateFormatter().date(from: timeRaw)
    }
    return ActionAuditEntry(
      tool: tool,
      timeRaw: timeRaw,
      time: parsed,
      result: result,
      approvedBy: approvedBy,
      argsHash: argsHash
    )
  }

  /// Newest first. Skips blank or malformed lines.
  static func loadRecent(from url: URL = defaultURL, limit: Int = 50) -> [ActionAuditEntry] {
    guard limit > 0,
          let text = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    var entries: [ActionAuditEntry] = []
    entries.reserveCapacity(min(limit, 64))
    for line in text.split(separator: "\n", omittingEmptySubsequences: false).reversed() {
      guard let entry = parseLine(String(line)) else { continue }
      entries.append(entry)
      if entries.count >= limit { break }
    }
    return entries
  }

  static var defaultURL: URL {
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Arthur", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("audit.jsonl")
  }
}
