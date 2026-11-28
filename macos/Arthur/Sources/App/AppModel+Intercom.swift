import Foundation

@MainActor
extension AppModel {
  func intercomCall(_ path: String, method: String, body: Data?) async -> (Data, Int)? {
    guard let url = config.httpURL(path: path) else { return nil }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(config.deviceToken)", forHTTPHeaderField: "Authorization")
    request.setValue(config.deviceId, forHTTPHeaderField: "X-Device-Id")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body
    }
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse
    else { return nil }
    return (data, http.statusCode)
  }

  func resumeWake() {
    guard !previewCanvas else { return }
    guard wakeWord, micGranted, !holding, !preparingTalk, phase == .idle else {
      if !holding, !wakeWord || !micGranted {
        audio.setWakeWanted(false)
      }
      if !wakeWord { wakeMuted = false }
      return
    }
    wakeMuted = AudioIO.inputHardwareMuted()
    if wakeMuted {
      audio.setWakeWanted(false)
      return
    }
    audio.setWakeWanted(true)
  }

  func noteFalseWake() {
    wakeTurn = false
    let count = ConfigStore.bumpWakeFalseAccepts()
    NSLog("arthur wake false-accept count=%d", count)
  }
}
