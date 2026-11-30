import SwiftUI

/// Schedules from Arbiter via `/v1/desk/schedules`. Cancel and complete
/// reuse the same desk actions as Memory.
struct RoutinesDesk: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    @Bindable var model = model
    NavigationStack {
      Form {
        if !model.deskStatus.isEmpty {
          Section {
            HStack {
              Text(model.deskStatus).font(.callout).foregroundStyle(Color.secondary)
              Spacer()
              Button("Dismiss") { model.deskStatus = "" }.font(.caption.weight(.semibold))
            }
          }
        }
        if model.deskLoadState.isLoading {
          Section {
            HStack(spacing: 8) {
              ProgressView().controlSize(.small)
              Text("Loading…").foregroundStyle(Color.secondary)
            }
          }
        } else if let failure = model.deskLoadState.failureMessage {
          Section {
            VStack(alignment: .leading, spacing: 8) {
              Label(failure, systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(ArthurTheme.error)
              Button("Retry") { model.loadDesk() }
                .accessibilityLabel("Retry loading routines")
            }
          }
        }
        Section {
          if model.deskLoadState == .loaded, model.deskSchedules.isEmpty {
            Text("No upcoming routines").foregroundStyle(Color.secondary)
          }
          ForEach(model.deskSchedules) { item in
            VStack(alignment: .leading, spacing: 6) {
              Text(item.message.isEmpty ? item.phrase : item.message)
                .font(.body.weight(.semibold))
              if !item.phrase.isEmpty {
                Text(item.phrase).font(.caption).foregroundStyle(Color.secondary)
              }
              DeskFlow(spacing: 16) {
                Button("Complete") { model.finishSchedule(item.id, status: "completed") }
                Button("Cancel") { model.finishSchedule(item.id, status: "canceled") }
              }
              .buttonStyle(.borderless)
            }.padding(.vertical, 4)
          }
        } header: {
          Text("Schedules")
        } footer: {
          Text("These are Arbiter reminders Arthur can speak. Completing or canceling stops them.")
        }
      }
      .formStyle(.grouped)
      .navigationTitle("Routines")
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .onAppear { model.loadDesk() }
    }
    #if os(macOS)
    .frame(minWidth: 520, minHeight: 480)
    #endif
  }
}

#if DEBUG
#Preview("Routines · empty") {
  RoutinesDesk().environment(AppModel.previewCanvas()).frame(width: 560, height: 520)
}
#Preview("Routines · populated") {
  let m = AppModel.previewCanvas()
  m.deskLoadState = .loaded
  m.deskSchedules = [
    DeskSchedule(id: 3, message: "Water the plants", phrase: "tomorrow at 9:00 am", status: "active"),
  ]
  return RoutinesDesk().environment(m).frame(width: 560, height: 520)
}
#endif
