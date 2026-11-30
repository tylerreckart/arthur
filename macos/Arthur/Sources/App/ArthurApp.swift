import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@main
struct ArthurApp: App {
  #if os(macOS)
  @NSApplicationDelegateAdaptor(ArthurAppDelegate.self) private var appDelegate
  #endif
  @State private var model = AppModel()

  var body: some Scene {
    @Bindable var model = model
    WindowGroup("Arthur", id: "main") {
      ArthurWindowRoot()
        .environment(model)
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 520)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
          DeskAccessory.shared.detach()
          model.stop()
        }
        #else
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
          model.stop()
        }
        #endif
    }
    #if os(macOS)
    .defaultSize(width: 520, height: 680)
    .windowResizability(.contentMinSize)
    #endif
    .commands {
      CommandGroup(replacing: .newItem) {}
      CommandMenu("Arthur") {
        Button("New Conversation") { model.newConversation() }
          .keyboardShortcut("n", modifiers: [.command])
          .disabled(!model.canStartConversation || model.conversationIsEmpty)
        Divider()
        Button("Settings…") { model.settingsOpen = true }
          .keyboardShortcut(",", modifiers: [.command])
        Button("Routines…") { model.routinesOpen = true }
        Button("Skills…") { model.skillsOpen = true }
        Button("Sub Agents…") { model.subAgentsOpen = true }
        Button("Ask Arthur") { model.focusComposer() }
          .keyboardShortcut("l", modifiers: [.command])
        Toggle("Quiet Text Mode", isOn: $model.quietTextMode)
        Divider()
        Button(model.soundOn ? "Mute Sound" : "Unmute Sound") {
          model.soundOn.toggle()
        }
      }
      CommandGroup(after: .textEditing) {
        Button("Ask Arthur") { model.focusComposer() }
          .keyboardShortcut("k", modifiers: [.command])
      }
    }
  }
}

#if os(macOS)
/// Keeps the process alive after the chat window closes so the menu-bar droplet
/// and global PTT hotkey stay armed, like the hallway button.
final class ArthurAppDelegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      DeskAccessory.shared.revealMainWindow()
    }
    return true
  }

  func applicationWillTerminate(_ notification: Notification) {
    DeskAccessory.shared.detach()
  }
}
#endif

private struct ArthurWindowRoot: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    ContentView()
      .onAppear {
        model.start()
        #if os(macOS)
        DeskAccessory.shared.attach(model: model) {
          NSApp.activate(ignoringOtherApps: true)
          openWindow(id: "main")
        }
        #endif
      }
  }
}
