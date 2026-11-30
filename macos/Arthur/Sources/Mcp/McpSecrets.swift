import Foundation
#if os(macOS)
import Security
#endif

/// Pure helpers for MCP bearer secrets keyed by server name.
/// Keychain persistence is macOS-only; file registry format stays unchanged.
enum McpBearerSecrets {
  /// Authorization header value on a hosted server, if present.
  static func authorization(from server: McpServer) -> String? {
    let headers = server.httpHeaders
    guard let key = headers.keys.first(where: {
      $0.caseInsensitiveCompare("Authorization") == .orderedSame
    }) else { return nil }
    let value = headers[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return value.isEmpty ? nil : value
  }

  /// Prefer Keychain (or any injected map) over the value already on the server.
  static func overlay(_ servers: [McpServer], secretForName: (String) -> String?) -> [McpServer] {
    servers.map { server in
      guard let secret = secretForName(server.name)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !secret.isEmpty
      else { return server }
      return applying(authorization: secret, to: server)
    }
  }

  static func applying(authorization: String, to server: McpServer) -> McpServer {
    guard server.isHosted, let remote = server.remoteCommand else { return server }
    var headers = remote.headers
    if let key = headers.keys.first(where: {
      $0.caseInsensitiveCompare("Authorization") == .orderedSame
    }) {
      headers.removeValue(forKey: key)
    }
    headers["Authorization"] = authorization
    var next = McpServer.hosted(
      name: server.name,
      url: remote.url,
      headers: headers,
      extra: remote.extra,
      env: server.env
    )
    next.enabled = server.enabled
    next.initTimeoutMs = server.initTimeoutMs
    next.callTimeoutMs = server.callTimeoutMs
    return next
  }
}

#if os(macOS)
/// Thin Keychain wrapper for MCP bearer headers and OAuth token blobs.
enum McpKeychain {
  static let service = "run.intercom.arthur.mcp"

  static func bearerAccount(_ serverName: String) -> String {
    "bearer.\(McpServer.canonicalName(serverName))"
  }

  static func oauthAccount(resource: String) -> String {
    "oauth.\(resource)"
  }

  @discardableResult
  static func set(_ value: String, account: String) -> Bool {
    let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedAccount.isEmpty,
          let data = value.data(using: .utf8)
    else { return false }
    delete(account: trimmedAccount)
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: trimmedAccount,
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
    ]
    return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
  }

  static func get(account: String) -> String? {
    let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedAccount.isEmpty else { return nil }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: trimmedAccount,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess,
          let data = item as? Data,
          let text = String(data: data, encoding: .utf8),
          !text.isEmpty
    else { return nil }
    return text
  }

  @discardableResult
  static func delete(account: String) -> Bool {
    let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedAccount.isEmpty else { return false }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: trimmedAccount,
    ]
    let status = SecItemDelete(query as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
  }

  static func setBearer(_ value: String, server: String) {
    let account = bearerAccount(server)
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      delete(account: account)
    } else {
      set(trimmed, account: account)
    }
  }

  static func bearer(server: String) -> String? {
    get(account: bearerAccount(server))
  }

  static func deleteBearer(server: String) {
    delete(account: bearerAccount(server))
  }

  static func setOAuthTokenJSON(_ json: String, resource: String) {
    let account = oauthAccount(resource: resource)
    let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      delete(account: account)
    } else {
      set(trimmed, account: account)
    }
  }

  static func oauthTokenJSON(resource: String) -> String? {
    get(account: oauthAccount(resource: resource))
  }
}
#endif
