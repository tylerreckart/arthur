import AVFoundation
import SwiftUI

struct SettingsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var settingsPath = NavigationPath()

  var body: some View {
    @Bindable var model = model
    NavigationStack(path: $settingsPath) {
      Form {
        Section {
          Text("Switches and pickers apply right away. Done saves MCP servers and reconnects.")
            .font(.caption).foregroundStyle(.secondary)
        }
        Section {
          SettingsValue(title: "Address", value: model.config.httpAddress, monospaced: true)
          SettingsValue(title: "Socket", value: model.config.socketAddress, monospaced: true)
          SettingsValue(
            title: "Status",
            value: connectionStatus,
            valueColor: model.phase == .disconnected ? Color.primary : Color.secondary
          )
          SettingsValue(title: "Device", value: model.config.deviceId, monospaced: true)
          SettingsValue(
            title: "Token",
            value: model.config.deviceToken.isEmpty ? "missing" : "present",
            valueColor: model.config.deviceToken.isEmpty ? .red : .secondary
          )
        } header: {
          Text("Connection")
        } footer: {
          #if os(macOS)
          Text("This Mac talks to the Intercom named in the Xcode project. Rebuild after changing the host, the ports, or the device id. A token in Secrets.xcconfig is used when that file sets one. Otherwise Arthur reads device_token from a local intercom.json. Set the device id to the hallway device if this Mac should share that conversation.")
          #else
          Text("This device talks to the Intercom named in the Xcode project. It keeps its own conversation, separate from the Mac. A token in Secrets.xcconfig is used when that file sets one. Otherwise Arthur reads device_token from a local intercom.json.")
          #endif
        }
        #if DEBUG
        Section {
          Toggle("Override the Xcode project", isOn: overrideBinding)
          if model.connectionOverride {
            LabeledContent("Host") {
              TextField("127.0.0.1", text: $model.config.host)
            }
            LabeledContent("HTTP") {
              TextField("8090", value: $model.config.httpPort, format: .number)
                .multilineTextAlignment(.trailing)
            }
            LabeledContent("WebSocket") {
              TextField("8093", value: $model.config.wsPort, format: .number)
                .multilineTextAlignment(.trailing)
            }
            Toggle("TLS", isOn: $model.config.tls)
            LabeledContent("Device") {
              TextField("mac-arthur", text: $model.config.deviceId)
            }
          }
        } header: {
          Text("Debug")
        } footer: {
          Text("A Debug build can talk to another Intercom without a rebuild. Release and Remote ignore this and use the Xcode project.")
        }
        #endif

        Section {
          LabeledContent("Access") {
            Text(model.micGranted ? "Allowed" : "Off")
              .foregroundStyle(model.micGranted ? Color.secondary : Color.primary)
          }
          if !model.micGranted {
            Button(microphoneAccessTitle) {
              model.requestMicrophoneAccess()
            }
          }
          Picker("Input", selection: $model.microphoneID) {
            Text("System default").tag("")
            ForEach(model.microphones) { mic in
              Text(mic.name).tag(mic.id)
            }
            if !model.microphoneID.isEmpty,
               !model.microphones.contains(where: { $0.id == model.microphoneID }) {
              Text("Unavailable").tag(model.microphoneID)
            }
          }
        } header: {
          Text("Microphone")
        } footer: {
          Text(microphoneFooter)
        }

        Section {
          Toggle("Quiet text mode", isOn: $model.quietTextMode)
        } header: {
          Text("Typing")
        } footer: {
          #if os(macOS)
          Text("When on, Space will not start push-to-talk. \(model.pttHotkey.display) and the menu-bar droplet still talk.")
          #else
          Text("When on, the microphone stays quiet until you hold the talk button.")
          #endif
        }

        #if os(macOS)
        Section {
          Picker("Shortcut", selection: $model.pttHotkey) {
            ForEach(pttHotkeyChoices) { hotkey in
              Text(hotkey.display).tag(hotkey)
            }
          }
        } header: {
          Text("Push to talk")
        } footer: {
          Text(pttHotkeyFooter)
        }
        #endif

        Section {
          Picker("Calendar", selection: $model.calendarSharing) {
            ForEach(CalendarSharing.allCases, id: \.self) { choice in
              Text(choice.settingsLabel).tag(choice)
            }
          }
          #if os(macOS)
          Toggle("App and selection", isOn: $model.seesFront)
          if model.seesFront, !FrontDesk.trusted {
            Button("Allow Accessibility") { FrontDesk.prompt() }
          }
          Toggle("Look at the screen", isOn: $model.screenLook)
          if model.screenLook, !ScreenLook.allowed {
            Button("Allow Screen Recording") { ScreenLook.requestAccess() }
          }
          Toggle("Reminders, Finder, Contacts, Notes, and Mail", isOn: $model.macTools)
          #endif
          Toggle("Wake word", isOn: $model.wakeWord)
          if model.wakeWord, model.wakeMuted {
            Text("The microphone is muted.")
              .foregroundStyle(.secondary)
          }
          Picker("Initiative", selection: $model.initiative) {
            ForEach(InitiativePreference.allCases) { choice in
              Text(choice.settingsLabel).tag(choice)
            }
          }
        } header: {
          #if os(macOS)
          Text("This Mac")
          #else
          Text("This device")
          #endif
        } footer: {
          #if os(macOS)
          Text("Today and tomorrow stay on this Mac. Arthur does not read the app in front of you, your reminders, contacts, notes, or the screen unless you turn that on. A file you drop is included with the next question. A change, a Mail draft, and opening something wait until you approve. He does not send mail. Wake word listens for “Arthur” and starts a hands-free turn. It stays off until you turn it on, and it stays quiet while the microphone is muted. Initiative (off, quiet, or normal) rides on presence and local context. Restart arbiter --api once after Arthur first writes these tools.")
          #else
          Text("Today and tomorrow stay on this device. Arthur does not put the list in the transcript. Attach a file with the paperclip; it goes with the next question. Wake word listens for “Arthur” and starts a hands-free turn. It stays off until you turn it on, and it stays quiet while the microphone is muted. Initiative (off, quiet, or normal) rides on presence and local context.")
          #endif
        }

        McpSettingsSection()

        if !model.mcpSaveError.isEmpty {
          Section {
            Text(model.mcpSaveError)
              .foregroundStyle(.red)
          }
        }
      }
      .formStyle(.grouped)
      .navigationTitle("Settings")
      .navigationDestination(for: McpEditorRoute.self) { route in
        McpServerEditor(route: route, server: mcpServer(for: route))
      }
      .toolbar {
        if settingsPath.isEmpty {
          ToolbarItem(placement: .cancellationAction) {
            Button("Reconnect") { model.reloadConnection() }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Done") {
              model.applySettings()
              dismiss()
            }
          }
        }
      }
      .onAppear {
        model.loadMcpRegistry()
        model.refreshMicrophones()
      }
    }
    #if os(macOS)
    .frame(minWidth: 520, minHeight: 560)
    #endif
  }

  private var connectionStatus: String {
    switch model.phase {
    case .disconnected:
      return model.healthDetail
    case .connecting:
      return "Connecting"
    case .idle, .listening, .thinking, .speaking:
      if model.healthDetail.hasSuffix(" down") { return model.healthDetail }
      return "Connected"
    }
  }

  #if DEBUG
  private var overrideBinding: Binding<Bool> {
    Binding(
      get: { model.connectionOverride },
      set: { on in
        model.connectionOverride = on
        guard !on else { return }
        model.reloadConnection()
      }
    )
  }
  #endif

  private func mcpServer(for route: McpEditorRoute) -> McpServer? {
    switch route {
    case .edit(let name):
      return model.mcpServers.first { $0.name == name }
    case .preset(let preset):
      return preset.server
    case .add:
      return nil
    }
  }

  #if os(macOS)
  private var pttHotkeyChoices: [PTTHotkey] {
    var items = PTTHotkey.presets
    if !items.contains(model.pttHotkey) {
      items.insert(model.pttHotkey, at: 0)
    }
    return items
  }

  private var pttHotkeyFooter: String {
    var text = "Hold \(model.pttHotkey.display) from anywhere — the Arthur window does not need to be focused."
    if model.quietTextMode {
      text += " Quiet text is on, so Space will not start talk inside the window."
    } else {
      text += " Space still works as push-to-talk inside the window when you are not typing."
    }
    text += " The default shortcut uses the system hotkey API and does not need Accessibility or Input Monitoring."
    if DeskAccessory.shared.usingInputMonitoringFallback {
      text += " Arthur could not register that system hotkey, so it is listening with a global key monitor. Grant Input Monitoring to Arthur in System Settings → Privacy & Security if the shortcut does nothing while another app is focused."
    }
    return text
  }
  #endif

  private var microphoneAccessTitle: String {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .denied, .restricted:
      #if os(macOS)
      return "Open System Settings"
      #else
      return "Open Settings"
      #endif
    default:
      return "Allow microphone"
    }
  }

  private var microphoneFooter: String {
    if !model.microphoneID.isEmpty,
       !model.microphones.contains(where: { $0.id == model.microphoneID }) {
      return "That microphone is unplugged. Arthur will use the system default until it comes back."
    }
    if let chosen = model.microphones.first(where: { $0.id == model.microphoneID }) {
      return "Arthur records from \(chosen.name) while you hold talk."
    }
    let system = AudioIO.captureDevice(preferredID: "")?.localizedName ?? "the current microphone"
    return "System default is \(system). Arthur follows it until you pick an input."
  }
}

/// A settings fact. On a phone the value sits under the label so a long address can wrap.
private struct SettingsValue: View {
  var title: String
  var value: String
  var monospaced = false
  var valueColor: Color = .primary

  var body: some View {
    DeskSpanHost { span in
      if DeskMeasure.stacks(span) {
        VStack(alignment: .leading, spacing: 4) {
          Text(title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
          valueText
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
      } else {
        LabeledContent(title) {
          valueText
            .multilineTextAlignment(.trailing)
            .lineLimit(3)
        }
      }
    }
  }

  private var valueText: some View {
    Text(value)
      .font(monospaced ? .body.monospaced() : .body)
      .foregroundStyle(valueColor)
      .textSelection(.enabled)
  }
}


#if DEBUG
#Preview("Settings") {
  SettingsView()
    .environment(AppModel.previewCanvas())
    .frame(width: 560, height: 680)
    .preferredColorScheme(.dark)
}
#endif
