import SwiftUI

enum McpEditorRoute: Hashable {
  case add
  case edit(String)
  /// Prefills the editor with a curated template the user can finish (token, path).
  case preset(McpConnectPreset)
}

enum McpConnectPreset: String, Hashable, CaseIterable {
  case github
  case filesystem
  case fetch

  var buttonTitle: String {
    switch self {
    case .github: return "Connect GitHub"
    case .filesystem: return "Connect Filesystem"
    case .fetch: return "Connect Fetch"
    }
  }

  var server: McpServer {
    switch self {
    case .github: return .github()
    case .filesystem: return .filesystem()
    case .fetch: return .fetch()
    }
  }
}

struct McpSettingsSection: View {
  @Environment(AppModel.self) private var model
  @State private var confirmRemove: String?

  var body: some View {
    Section {
      if model.mcpServers.isEmpty {
        Text("No MCP servers yet. Connect one by its URL, or add a local command.")
          .foregroundStyle(.secondary)
      } else {
        ForEach(model.mcpServers) { server in
          McpServerRow(server: server) {
            confirmRemove = server.name
          }
        }
      }

      NavigationLink(value: McpEditorRoute.add) {
        Label("Connect a server", systemImage: "link")
      }
      Button("Add Playwright") {
        model.upsertMcp(McpServer.playwright())
      }
      .disabled(model.mcpServers.contains { $0.name == "playwright" })
      ForEach(McpConnectPreset.allCases, id: \.self) { preset in
        if model.mcpServers.contains(where: { $0.name == preset.server.name }) {
          Button(preset.buttonTitle) {}
            .disabled(true)
        } else {
          NavigationLink(value: McpEditorRoute.preset(preset)) {
            Text(preset.buttonTitle)
          }
        }
      }
    } header: {
      Text("MCP servers")
    } footer: {
      VStack(alignment: .leading, spacing: 4) {
        Text(model.mcpRegistryPath)
          .font(.system(.caption, design: .monospaced))
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
        Text(footerCopy)
      }
    }
    .confirmationDialog(
      "Remove \(confirmRemove ?? "this server")?",
      isPresented: Binding(
        get: { confirmRemove != nil },
        set: { if !$0 { confirmRemove = nil } }
      )
    ) {
      Button("Remove", role: .destructive) {
        if let name = confirmRemove { model.removeMcp(name) }
        confirmRemove = nil
      }
    }
  }

  private var footerCopy: String {
    let presets =
      "GitHub needs a personal access token in the environment. Filesystem defaults to your home folder. Fetch needs no credentials."
    if model.arbiterReachable {
      #if os(macOS)
      return "Connect talks to the server from this Mac. Saving registers it with Arbiter for the next voice turn. \(presets)"
      #else
      return "Connect talks to the server from this device. Saving registers it with Arbiter for the next voice turn. \(presets)"
      #endif
    }
    #if os(macOS)
    return "Saved on this Mac. Intercom cannot reach Arbiter right now, so a voice turn will not see these servers until Arbiter is back. \(presets)"
    #else
    return "Saved on this device. Intercom cannot reach Arbiter right now, so a voice turn will not see these servers until Arbiter is back. \(presets)"
    #endif
  }
}

private struct McpServerRow: View {
  @Environment(AppModel.self) private var model
  let server: McpServer
  var onRemove: () -> Void

  var body: some View {
    DeskSpanHost { span in
      if DeskMeasure.stacks(span) {
        VStack(alignment: .leading, spacing: 8) {
          serverLink
          HStack(spacing: 12) {
            enabledToggle(compact: false)
            removeMenu(span)
          }
        }
      } else {
        HStack(alignment: .center, spacing: 10) {
          serverLink
          enabledToggle(compact: true)
          removeMenu(span)
        }
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(server.name), \(server.transportLabel), \(server.endpointLine), \(statusLabel)")
  }

  private var serverLink: some View {
    NavigationLink(value: McpEditorRoute.edit(server.name)) {
      VStack(alignment: .leading, spacing: 2) {
        Text(server.name)
          .font(.body)
        Text(server.endpointLine)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .truncationMode(.middle)
        Text(statusLabel)
          .font(.subheadline)
          .foregroundStyle(statusColor)
          .lineLimit(2)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func enabledToggle(compact: Bool) -> some View {
    Toggle("Enabled", isOn: Binding(
      get: { server.enabled },
      set: { model.setMcpEnabled(server.name, $0) }
    ))
    .labelsHidden()
    .toggleStyle(.switch)
    .controlSize(compact ? .small : .regular)
    .frame(minHeight: compact ? nil : DeskMeasure.minimumHit, alignment: .leading)
  }

  private func removeMenu(_ span: DeskSpan) -> some View {
    Menu {
      Button("Remove", role: .destructive, action: onRemove)
    } label: {
      Image(systemName: "ellipsis.circle")
        .frame(width: DeskMeasure.hit(span), height: DeskMeasure.hit(span))
    }
    .menuStyle(.borderlessButton)
    .accessibilityLabel("Remove \(server.name)")
  }

  private var statusLabel: String {
    if !server.enabled { return "Disabled" }
    if let probe = model.mcpProbes[server.name] { return probe.summary }
    if model.arbiterReachable { return "Enabled" }
    return "Enabled · Arbiter unreachable"
  }

  private var statusColor: Color {
    if let probe = model.mcpProbes[server.name], !probe.ok, server.enabled { return .red }
    return .secondary
  }
}
