import Foundation
import SQLite3
#if !os(macOS)
import UIKit
#endif

struct DeviceSession: Identifiable, Hashable {
  var id: String { deviceId }
  let deviceId: String
  let conversationId: Int64
  let lastTurnId: String
}

enum ConfigStore {
  private static let configPathKey = "arthur.configPath"
  private static let deviceIdKey = "arthur.deviceId"
  private static let hostKey = "arthur.host"
  private static let httpPortKey = "arthur.httpPort"
  private static let wsPortKey = "arthur.wsPort"
  private static let tlsKey = "arthur.tls"
  private static let connectionOverrideKey = "arthur.connectionOverride"
  private static let soundOnKey = "arthur.soundOn"
  private static let pttKeyCodeKey = "arthur.pttKeyCode"
  private static let pttModifiersKey = "arthur.pttModifierFlags"
  private static let quietTextKey = "arthur.quietTextMode"
  private static let microphoneKey = "arthur.microphoneID"
  private static let calendarSharingKey = "arthur.calendarSharing"
  private static let seesFrontKey = "arthur.seesFront"
  private static let screenLookKey = "arthur.screenLook"
  private static let wakeWordKey = "arthur.wakeWord"
  private static let wakeFalseAcceptsKey = "arthur.wakeFalseAccepts"
  private static let macToolsKey = "arthur.macTools"
  private static let initiativeKey = "arthur.initiative"
  private static let installIdKey = "arthur.installId"

  static func load() -> ClientConfig {
    let path = resolvedConfigPath()
    let json = readJSON(path) ?? [:]
    let jsonToken = json["device_token"] as? String ?? ""
    let sampleRate = intValue(json["sample_rate"], 24000)
    let sessionDb = expandHome(json["session_db"] as? String ?? "~/.intercom/sessions.db")
    let deployed = IntercomDeployment.read(Bundle.main.infoDictionary ?? [:])
    let resolved = IntercomDeployment.resolve(
      deployed: deployed,
      jsonToken: jsonToken,
      override: connectionOverride()
    )
    return ClientConfig(
      configPath: path,
      host: resolved.host,
      httpPort: resolved.httpPort,
      wsPort: resolved.wsPort,
      tls: resolved.tls,
      deviceToken: resolved.deviceToken,
      deviceId: installDeviceId(resolved.deviceId),
      sessionDb: sessionDb,
      sampleRate: sampleRate
    )
  }

  static func loadConnectionOverride() -> Bool {
    #if DEBUG
    return UserDefaults.standard.bool(forKey: connectionOverrideKey)
    #else
    return false
    #endif
  }

  static func saveConnectionOverride(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: connectionOverrideKey)
  }

  static func saveOverriddenConnection(_ config: ClientConfig) {
    let defaults = UserDefaults.standard
    defaults.set(config.host, forKey: hostKey)
    defaults.set(config.httpPort, forKey: httpPortKey)
    defaults.set(config.wsPort, forKey: wsPortKey)
    defaults.set(config.tls, forKey: tlsKey)
    defaults.set(config.deviceId, forKey: deviceIdKey)
  }

  private static func connectionOverride() -> IntercomDeployment.Override? {
    #if DEBUG
    let defaults = UserDefaults.standard
    guard defaults.bool(forKey: connectionOverrideKey) else { return nil }
    return IntercomDeployment.Override(
      host: defaults.string(forKey: hostKey) ?? "",
      httpPort: defaults.object(forKey: httpPortKey) == nil ? 0 : defaults.integer(forKey: httpPortKey),
      wsPort: defaults.object(forKey: wsPortKey) == nil ? 0 : defaults.integer(forKey: wsPortKey),
      tls: defaults.bool(forKey: tlsKey),
      deviceId: defaults.string(forKey: deviceIdKey) ?? ""
    )
    #else
    return nil
    #endif
  }

  static func loadSoundOn() -> Bool {
    if UserDefaults.standard.object(forKey: soundOnKey) == nil { return true }
    return UserDefaults.standard.bool(forKey: soundOnKey)
  }

  static func saveSoundOn(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: soundOnKey)
  }

  static func loadDraft() -> String {
    guard let data = try? Data(contentsOf: draftURL()),
          let text = String(data: data, encoding: .utf8)
    else { return "" }
    return text
  }

  static func saveDraft(_ text: String) {
    let url = draftURL()
    let dir = url.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if text.isEmpty {
      try? FileManager.default.removeItem(at: url)
      return
    }
    try? text.data(using: .utf8)?.write(to: url, options: .atomic)
  }

  static func loadPTTHotkey() -> (keyCode: UInt16, modifiers: UInt)? {
    let defaults = UserDefaults.standard
    guard defaults.object(forKey: pttKeyCodeKey) != nil else { return nil }
    let code = UInt16(clamping: defaults.integer(forKey: pttKeyCodeKey))
    let modifiers = UInt(bitPattern: defaults.integer(forKey: pttModifiersKey))
    return (code, modifiers)
  }

  static func savePTTHotkey(keyCode: UInt16, modifiers: UInt) {
    UserDefaults.standard.set(Int(keyCode), forKey: pttKeyCodeKey)
    UserDefaults.standard.set(Int(modifiers), forKey: pttModifiersKey)
  }

  static func loadQuietTextMode() -> Bool {
    UserDefaults.standard.bool(forKey: quietTextKey)
  }

  static func saveQuietTextMode(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: quietTextKey)
  }

  static func loadMicrophoneID() -> String {
    UserDefaults.standard.string(forKey: microphoneKey) ?? ""
  }

  static func saveMicrophoneID(_ id: String) {
    UserDefaults.standard.set(id, forKey: microphoneKey)
  }

  static func loadCalendarSharing() -> CalendarSharing {
    let raw = UserDefaults.standard.string(forKey: calendarSharingKey) ?? ""
    return CalendarSharing(rawValue: raw) ?? .off
  }

  static func saveCalendarSharing(_ sharing: CalendarSharing) {
    UserDefaults.standard.set(sharing.rawValue, forKey: calendarSharingKey)
  }

  static func loadSeesFront() -> Bool {
    UserDefaults.standard.bool(forKey: seesFrontKey)
  }

  static func saveSeesFront(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: seesFrontKey)
  }

  static func loadScreenLook() -> Bool {
    UserDefaults.standard.bool(forKey: screenLookKey)
  }

  static func saveScreenLook(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: screenLookKey)
  }

  static func loadWakeWord() -> Bool {
    UserDefaults.standard.bool(forKey: wakeWordKey)
  }

  static func saveWakeWord(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: wakeWordKey)
  }

  static func bumpWakeFalseAccepts() -> Int {
    let count = UserDefaults.standard.integer(forKey: wakeFalseAcceptsKey) + 1
    UserDefaults.standard.set(count, forKey: wakeFalseAcceptsKey)
    return count
  }

  static func loadMacTools() -> Bool {
    UserDefaults.standard.bool(forKey: macToolsKey)
  }

  static func saveMacTools(_ on: Bool) {
    UserDefaults.standard.set(on, forKey: macToolsKey)
  }

  static func loadInitiative() -> InitiativePreference {
    let raw = UserDefaults.standard.string(forKey: initiativeKey) ?? ""
    return InitiativePreference(rawValue: raw) ?? .normal
  }

  static func saveInitiative(_ preference: InitiativePreference) {
    UserDefaults.standard.set(preference.rawValue, forKey: initiativeKey)
  }

  static func loadTranscript(deviceId: String) -> [DiscussionLine] {
    guard !deviceId.isEmpty,
          let data = try? Data(contentsOf: transcriptURL()),
          let all = try? JSONDecoder().decode([String: [DiscussionLine]].self, from: data)
    else { return [] }
    return all[deviceId] ?? []
  }

  static func saveTranscript(_ lines: [DiscussionLine], deviceId: String) {
    guard !deviceId.isEmpty else { return }
    var all: [String: [DiscussionLine]] = [:]
    if let data = try? Data(contentsOf: transcriptURL()),
       let decoded = try? JSONDecoder().decode([String: [DiscussionLine]].self, from: data) {
      all = decoded
    }
    all[deviceId] = lines
    let dir = transcriptURL().deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if let data = try? JSONEncoder().encode(all) {
      try? data.write(to: transcriptURL(), options: .atomic)
    }
  }

  static func loadLibrary(deviceId: String) -> ConversationLibrary {
    guard !deviceId.isEmpty,
          let data = try? Data(contentsOf: libraryURL()),
          let all = try? JSONDecoder().decode([String: ConversationLibrary].self, from: data),
          var library = all[deviceId],
          !library.conversations.isEmpty
    else {
      return ConversationLibrary.imported(lines: loadTranscript(deviceId: deviceId))
    }
    if !library.conversations.contains(where: { $0.id == library.activeId }) {
      library.activeId = library.conversations[0].id
    }
    return library
  }

  static func saveLibrary(_ library: ConversationLibrary, deviceId: String) {
    guard !deviceId.isEmpty else { return }
    var all: [String: ConversationLibrary] = [:]
    if let data = try? Data(contentsOf: libraryURL()),
       let decoded = try? JSONDecoder().decode([String: ConversationLibrary].self, from: data) {
      all = decoded
    }
    all[deviceId] = library
    let dir = libraryURL().deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if let data = try? JSONEncoder().encode(all) {
      try? data.write(to: libraryURL(), options: .atomic)
    }
  }

  static func loadSessions(dbPath: String) -> [DeviceSession] {
    var db: OpaquePointer?
    guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
      return []
    }
    defer { sqlite3_close(db) }
    let sql = "SELECT device_id, conversation_id, last_turn_id FROM device_sessions ORDER BY updated_at DESC"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
    defer { sqlite3_finalize(stmt) }
    var out: [DeviceSession] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      guard let idPtr = sqlite3_column_text(stmt, 0) else { continue }
      let id = String(cString: idPtr)
      let conv = sqlite3_column_int64(stmt, 1)
      let turn = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
      out.append(DeviceSession(deviceId: id, conversationId: conv, lastTurnId: turn))
    }
    return out
  }

  private static func resolvedConfigPath() -> String {
    if let saved = UserDefaults.standard.string(forKey: configPathKey), FileManager.default.isReadableFile(atPath: saved) {
      return saved
    }
    #if os(macOS)
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    #else
    // On iOS, use the app's sandboxed Documents directory as a stand-in for a writable/readable base path
    let home = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path
    #endif
    let candidates = [
      "\(home)/dev/intercom/intercom.json",
      FileManager.default.currentDirectoryPath + "/intercom.json",
      Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("intercom.json").path,
    ]
    return candidates.first { FileManager.default.isReadableFile(atPath: $0) } ?? candidates[0]
  }

  private static func readJSON(_ path: String) -> [String: Any]? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          let obj = try? JSONSerialization.jsonObject(with: data),
          let json = obj as? [String: Any]
    else { return nil }
    return json
  }

  private static func intValue(_ raw: Any?, _ fallback: Int) -> Int {
    if let n = raw as? Int { return n }
    if let n = raw as? NSNumber { return n.intValue }
    return fallback
  }

  static func expandHome(_ path: String) -> String {
    if path.hasPrefix("~/") {
#if os(macOS)
      let homePath = FileManager.default.homeDirectoryForCurrentUser.path
#else
      // On iOS and other non-macOS platforms, use NSHomeDirectory() which returns the app sandbox root
      let homePath = NSHomeDirectory()
#endif
      return homePath + String(path.dropFirst(1))
    }
    return path
  }

  private static func supportDirectory() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Arthur", isDirectory: true)
  }

  private static func transcriptURL() -> URL {
    supportDirectory().appendingPathComponent("transcripts.json")
  }

  private static func libraryURL() -> URL {
    supportDirectory().appendingPathComponent("conversations.json")
  }

  private static func draftURL() -> URL {
    supportDirectory().appendingPathComponent("draft.txt")
  }

  /// The Mac keeps the build's device id. iPhone and iPad persist their own
  /// so three desks are three conversations on one Intercom.
  private static func installDeviceId(_ configured: String) -> String {
    #if os(macOS)
    return configured
    #else
    let idiom = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
    let token = installToken()
    let base = configured.trimmingCharacters(in: .whitespacesAndNewlines)
    if base.contains(token) { return base }
    if base.isEmpty || base == "mac-arthur" {
      return "\(idiom)-arthur-\(token)"
    }
    return "\(base)-\(idiom)-\(token)"
    #endif
  }

  #if !os(macOS)
  private static func installToken() -> String {
    let defaults = UserDefaults.standard
    if let existing = defaults.string(forKey: installIdKey),
       existing.count == 8,
       existing.allSatisfy({ $0.isHexDigit }) {
      return existing
    }
    let token = String(UUID().uuidString.prefix(8)).lowercased()
    defaults.set(token, forKey: installIdKey)
    return token
  }
  #endif
}
