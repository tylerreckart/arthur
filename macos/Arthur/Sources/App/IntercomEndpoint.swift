import Foundation

/// Where this build of the desk talks to Intercom.
///
/// The Xcode project supplies the host, ports, TLS flag, device id, and an
/// optional device token through Info.plist. A local `intercom.json` still
/// supplies the token when the build leaves it empty.
struct ClientConfig: Equatable {
  var configPath: String
  var host: String
  var httpPort: Int
  var wsPort: Int
  var tls: Bool
  var deviceToken: String
  var deviceId: String
  var sessionDb: String
  var sampleRate: Int

  var httpAddress: String {
    IntercomURL.display(scheme: tls ? "https" : "http", host: host, port: httpPort)
  }

  var socketAddress: String {
    IntercomURL.display(scheme: tls ? "wss" : "ws", host: host, port: wsPort)
  }

  func httpURL(path: String) -> URL? {
    IntercomURL.make(scheme: tls ? "https" : "http", host: host, port: httpPort, path: path)
  }

  func webSocketURL(token: String, deviceId: String) -> URL? {
    IntercomURL.make(
      scheme: tls ? "wss" : "ws",
      host: host,
      port: wsPort,
      path: "/v1/stream",
      query: [
        URLQueryItem(name: "token", value: token),
        URLQueryItem(name: "device_id", value: deviceId),
      ]
    )
  }

  func cancelURL(turnId: String) -> URL? {
    httpURL(path: "/v1/turns/\(turnId)/cancel")
  }
}

enum IntercomURL {
  static func make(
    scheme: String,
    host: String,
    port: Int,
    path: String,
    query: [URLQueryItem] = []
  ) -> URL? {
    let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, port > 0 else { return nil }
    var components = URLComponents()
    components.scheme = scheme
    components.host = trimmed
    if port != defaultPort(scheme) {
      components.port = port
    }
    components.path = path.hasPrefix("/") ? path : "/" + path
    if !query.isEmpty { components.queryItems = query }
    return components.url
  }

  static func display(scheme: String, host: String, port: Int) -> String {
    let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    if port > 0, port != defaultPort(scheme) {
      return "\(scheme)://\(trimmed):\(port)"
    }
    return "\(scheme)://\(trimmed)"
  }

  static func defaultPort(_ scheme: String) -> Int {
    switch scheme {
    case "https", "wss": return 443
    default: return 80
    }
  }
}

enum IntercomDeployment {
  static let hostKey = "ArthurIntercomHost"
  static let httpPortKey = "ArthurIntercomHttpPort"
  static let wsPortKey = "ArthurIntercomWsPort"
  static let tlsKey = "ArthurIntercomTLS"
  static let deviceIdKey = "ArthurDeviceId"
  static let deviceTokenKey = "ArthurDeviceToken"

  struct Values: Equatable {
    var host: String
    var httpPort: Int
    var wsPort: Int
    var tls: Bool
    var deviceId: String
    var deviceToken: String
  }

  /// A Debug-only stand-in for the build settings. Release and Remote ignore it.
  struct Override: Equatable {
    var host: String
    var httpPort: Int
    var wsPort: Int
    var tls: Bool
    var deviceId: String
  }

  static let local = Values(
    host: "127.0.0.1",
    httpPort: 8090,
    wsPort: 8093,
    tls: false,
    deviceId: "mac-arthur",
    deviceToken: ""
  )

  static func read(_ info: [String: Any]) -> Values {
    var values = local
    if let host = cleaned(info[hostKey]) {
      let parsed = hostParts(host)
      if !parsed.host.isEmpty { values.host = parsed.host }
      if let tls = parsed.tls { values.tls = tls }
    }
    if let port = portValue(info[httpPortKey]) { values.httpPort = port }
    if let port = portValue(info[wsPortKey]) { values.wsPort = port }
    if let tls = boolValue(info[tlsKey]) { values.tls = tls }
    if let id = cleaned(info[deviceIdKey]) { values.deviceId = id }
    if let token = cleaned(info[deviceTokenKey]) { values.deviceToken = token }
    return values
  }

  static func resolve(deployed: Values, jsonToken: String, override: Override?) -> Values {
    var values = deployed
    let token = jsonToken.trimmingCharacters(in: .whitespacesAndNewlines)
    if values.deviceToken.isEmpty { values.deviceToken = token }
    if let override {
      let host = override.host.trimmingCharacters(in: .whitespacesAndNewlines)
      if !host.isEmpty {
        let parsed = hostParts(host)
        if !parsed.host.isEmpty { values.host = parsed.host }
      }
      if override.httpPort > 0 { values.httpPort = override.httpPort }
      if override.wsPort > 0 { values.wsPort = override.wsPort }
      values.tls = override.tls
      let id = override.deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
      if !id.isEmpty { values.deviceId = id }
    }
    if values.host.isEmpty { values.host = local.host }
    if values.httpPort <= 0 { values.httpPort = local.httpPort }
    if values.wsPort <= 0 { values.wsPort = local.wsPort }
    if values.deviceId.isEmpty { values.deviceId = local.deviceId }
    return values
  }

  private static func cleaned(_ raw: Any?) -> String? {
    if raw is Bool { return nil }
    let text: String
    if let value = raw as? String {
      text = value.trimmingCharacters(in: .whitespacesAndNewlines)
    } else if let value = raw as? Int {
      text = String(value)
    } else if let value = raw as? NSNumber {
      text = value.stringValue
    } else {
      return nil
    }
    guard !text.isEmpty, !text.hasPrefix("$(") else { return nil }
    return text
  }

  private static func portValue(_ raw: Any?) -> Int? {
    guard let text = cleaned(raw), let port = Int(text), port > 0, port < 65536 else { return nil }
    return port
  }

  private static func boolValue(_ raw: Any?) -> Bool? {
    if let value = raw as? Bool { return value }
    guard let text = cleaned(raw)?.lowercased() else { return nil }
    switch text {
    case "yes", "true", "1": return true
    case "no", "false", "0": return false
    default: return nil
    }
  }

  /// A pasted URL is accepted as a host. The port settings stay in charge.
  private static func hostParts(_ raw: String) -> (host: String, tls: Bool?) {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    var tls: Bool?
    if let range = text.range(of: "://") {
      let scheme = text[..<range.lowerBound].lowercased()
      tls = scheme == "https" || scheme == "wss"
      text = String(text[range.upperBound...])
    }
    if let slash = text.firstIndex(of: "/") {
      text = String(text[..<slash])
    }
    if !text.contains("["), let colon = text.lastIndex(of: ":") {
      let tail = text[text.index(after: colon)...]
      if Int(tail) != nil {
        text = String(text[..<colon])
      }
    }
    return (text, tls)
  }
}

/// Whisper, Kokoro, and Arbiter as the desk reports them from `/health`.
enum IntercomHealth {
  static func failure(from obj: [String: Any]) -> String? {
    var parts: [String] = []
    if let whisper = obj["whisper"] as? [String: Any],
       !(whisper["ready"] as? Bool ?? false) {
      parts.append("whisper")
    }
    if let kokoro = obj["kokoro"] as? [String: Any],
       !(kokoro["ready"] as? Bool ?? false) {
      parts.append("kokoro")
    }
    if let arb = obj["arbiter"] as? [String: Any],
       !(arb["reachable"] as? Bool ?? false) {
      parts.append("arbiter")
    }
    guard !parts.isEmpty else { return nil }
    if parts.count == 1 { return "\(parts[0]) down" }
    return parts.joined(separator: ", ") + " down"
  }
}
