import Foundation

/// JSON-RPC surface for Arthur's on-Mac tools. Writes return a pending
/// approval instead of changing anything.
struct LocalToolHost {
  var act: (String, [String: Any]) -> String = { _, _ in
    "That action is not available."
  }
  var remindersText: () -> String = {
    "unavailable. Reminders are off. If they ask, say you cannot see them. Do not invent reminders."
  }
  var finderText: (String) -> String = { _ in
    "unavailable. Finder search is off. If they ask, say you cannot look. Do not invent files."
  }
  var contactsText: (String) -> String = { _ in
    "unavailable. Contacts search is off. If they ask, say you cannot look. Do not invent contacts."
  }
  var notesText: (String) -> String = { _ in
    "unavailable. Notes search is off. If they ask, say you cannot look. Do not invent notes."
  }
  /// action is "search" or "read". The second value is the query, title, or id.
  var conversationsText: (String, String) -> String = { _, _ in
    ConversationRecall.unavailable
  }
  var calendarText: (String) -> String

  /// Nil when the body is a notification and the HTTP server should answer 202.
  func respond(to body: [String: Any]) -> [String: Any]? {
    let method = body["method"] as? String ?? ""
    if method.hasPrefix("notifications/") || body["id"] == nil {
      return nil
    }
    let id = body["id"] ?? NSNull()
    let params = body["params"] as? [String: Any] ?? [:]
    switch method {
    case "initialize":
      let requested = params["protocolVersion"] as? String ?? ""
      let version = requested.isEmpty ? "2025-06-18" : requested
      return rpc(id, result: [
        "protocolVersion": version,
        "capabilities": ["tools": ["listChanged": false]],
        "serverInfo": ["name": "arthur", "version": "1.0"],
      ])
    case "tools/list":
      return rpc(id, result: ["tools": Self.tools])
    case "tools/call":
      return rpc(id, result: call(params))
    case "ping":
      return rpc(id, result: [:])
    default:
      return rpcError(id, code: -32601, message: "Unknown method.")
    }
  }

  private func call(_ params: [String: Any]) -> [String: Any] {
    let name = params["name"] as? String ?? ""
    let arguments = params["arguments"] as? [String: Any] ?? [:]
    switch name {
    case "calendar.read":
      let day = (arguments["day"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return [
        "content": [["type": "text", "text": calendarText(day)]],
        "isError": false,
      ]
    case "reminders.list":
      return [
        "content": [["type": "text", "text": remindersText()]],
        "isError": false,
      ]
    case "finder.search":
      let query = (arguments["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return [
        "content": [["type": "text", "text": finderText(query)]],
        "isError": false,
      ]
    case "contacts.search":
      let query = (arguments["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return [
        "content": [["type": "text", "text": contactsText(query)]],
        "isError": false,
      ]
    case "notes.search":
      let query = (arguments["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return [
        "content": [["type": "text", "text": notesText(query)]],
        "isError": false,
      ]
    case "conversations.search":
      let query = (arguments["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return [
        "content": [["type": "text", "text": conversationsText("search", query)]],
        "isError": false,
      ]
    case "conversations.read":
      let id = (arguments["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let title = (arguments["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      return [
        "content": [["type": "text", "text": conversationsText("read", id.isEmpty ? title : id)]],
        "isError": false,
      ]
    case "calendar.move", "calendar.create", "reminders.create", "reminders.complete",
         "finder.reveal", "mail.draft", "open.url", "open.app":
      let text = act(name, arguments)
      return [
        "content": [["type": "text", "text": text]],
        "isError": false,
      ]
    default:
      return [
        "content": [["type": "text", "text": "Unknown tool."]],
        "isError": true,
      ]
    }
  }

  private func rpc(_ id: Any, result: [String: Any]) -> [String: Any] {
    ["jsonrpc": "2.0", "id": id, "result": result]
  }

  private func rpcError(_ id: Any, code: Int, message: String) -> [String: Any] {
    ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
  }

  private static let tools: [[String: Any]] = [
    [
      "name": "calendar.read",
      "description": "Read the calendar on this Mac. day is today, tomorrow, or a weekday name. Returns unavailable when the user has not allowed it.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "day": ["type": "string", "description": "today, tomorrow, or a weekday. Omit for today and tomorrow."],
        ],
      ],
    ],
    [
      "name": "calendar.move",
      "description": "Propose moving one event. Does not move it. Pass title and/or from, plus to as 24-hour HH:MM. Set confirmed true only when the user already said just do it. Tell them nothing has changed until they approve.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "title": ["type": "string"],
          "from": ["type": "string", "description": "Current start, 24-hour HH:MM."],
          "to": ["type": "string", "description": "New start, 24-hour HH:MM."],
          "day": ["type": "string", "description": "today or tomorrow."],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["to"],
      ],
    ],
    [
      "name": "calendar.create",
      "description": "Propose a new event. Does not create it until they approve. start is 24-hour HH:MM. Set confirmed true only when they already said just do it.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "title": ["type": "string"],
          "start": ["type": "string"],
          "end": ["type": "string"],
          "day": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["title", "start"],
      ],
    ],
    [
      "name": "reminders.create",
      "description": "Propose a reminder. Does not create it until they approve. due is optional 24-hour HH:MM.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "title": ["type": "string"],
          "due": ["type": "string"],
          "day": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["title"],
      ],
    ],
    [
      "name": "reminders.complete",
      "description": "Propose completing a reminder. Does not complete it until they approve.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "title": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["title"],
      ],
    ],
    [
      "name": "reminders.list",
      "description": "List open reminders on this Mac. Returns unavailable when the user has not allowed it. Do not invent reminders.",
      "inputSchema": ["type": "object", "properties": [:]],
    ],
    [
      "name": "finder.search",
      "description": "Search file names in the user's home folder. Returns paths, not file contents. Returns unavailable when the user has not allowed it.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "query": ["type": "string", "description": "Words from the file name."],
        ],
        "required": ["query"],
      ],
    ],
    [
      "name": "contacts.search",
      "description": "Search Contacts on this Mac by name. Returns names with an email or phone when available. Read-only. Returns unavailable when the user has not allowed it. Do not invent contacts.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "query": ["type": "string", "description": "Words from the person's name."],
        ],
        "required": ["query"],
      ],
    ],
    [
      "name": "notes.search",
      "description": "Search Apple Notes titles on this Mac. Returns matching titles only, not note bodies. Read-only. Returns unavailable when Notes access is off. Do not invent notes.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "query": ["type": "string", "description": "Words from the note title."],
        ],
        "required": ["query"],
      ],
    ],
    [
      "name": "finder.reveal",
      "description": "Propose showing a file in Finder. Does not open it until they approve. path is an existing file in the home folder.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "path": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["path"],
      ],
    ],
    [
      "name": "mail.draft",
      "description": "Propose a Mail draft. Does not create it until they approve, and never sends it. to is an email address and may be omitted.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "to": ["type": "string"],
          "subject": ["type": "string"],
          "body": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["subject"],
      ],
    ],
    [
      "name": "open.url",
      "description": "Propose opening an http or https page. Does not open it until they approve.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "url": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["url"],
      ],
    ],
    [
      "name": "open.app",
      "description": "Propose opening an app by name, such as Safari. Does not open it until they approve.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "name": ["type": "string"],
          "confirmed": ["type": "boolean"],
        ],
        "required": ["name"],
      ],
    ],
    [
      "name": "conversations.search",
      "description": "Search saved conversations other than the one that is open. query is their words, or empty to list recent threads. Returns titles, ids, and short lines. The open conversation is omitted. Speak the substance. Do not mention ids or that you looked this up. Do not invent lines.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "query": ["type": "string", "description": "Words from the other conversation. Omit to list recent threads."],
        ],
      ],
    ],
    [
      "name": "conversations.read",
      "description": "Read one saved conversation other than the one that is open. Pass id or title from conversations.search. Speak the substance. Do not mention ids or that you looked this up. Do not invent lines.",
      "inputSchema": [
        "type": "object",
        "properties": [
          "id": ["type": "string", "description": "Conversation id from conversations.search."],
          "title": ["type": "string", "description": "Conversation title, when you do not have an id."],
        ],
      ],
    ],
  ]
}
