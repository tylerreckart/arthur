import XCTest

final class ArthurEndpointTests: XCTestCase {
  func testLocalBuildKeepsTheDeskOnThisMachine() {
    let values = IntercomDeployment.read([
      "ArthurIntercomHost": "127.0.0.1",
      "ArthurIntercomHttpPort": "8090",
      "ArthurIntercomWsPort": "8093",
      "ArthurIntercomTLS": "NO",
      "ArthurDeviceId": "mac-arthur",
    ])
    let config = sample(values)
    XCTAssertEqual(config.httpURL(path: "/health")?.absoluteString, "http://127.0.0.1:8090/health")
    XCTAssertEqual(config.httpAddress, "http://127.0.0.1:8090")
    XCTAssertEqual(config.socketAddress, "ws://127.0.0.1:8093")
    let socket = config.webSocketURL(token: "secret", deviceId: "mac-arthur")
    XCTAssertEqual(socket?.scheme, "ws")
    XCTAssertEqual(socket?.host, "127.0.0.1")
    XCTAssertEqual(socket?.port, 8093)
    XCTAssertEqual(socket?.path, "/v1/stream")
    XCTAssertTrue(socket?.query?.contains("token=secret") == true)
    XCTAssertTrue(socket?.query?.contains("device_id=mac-arthur") == true)
  }

  func testRemoteBuildUsesTLSWithoutRepeating443() {
    let values = IntercomDeployment.read([
      "ArthurIntercomHost": "https://intercom.example.com",
      "ArthurIntercomHttpPort": "443",
      "ArthurIntercomWsPort": "443",
      "ArthurIntercomTLS": "YES",
      "ArthurDeviceId": "mac-arthur",
      "ArthurDeviceToken": "from-the-build",
    ])
    XCTAssertEqual(values.host, "intercom.example.com")
    XCTAssertTrue(values.tls)
    XCTAssertEqual(values.deviceToken, "from-the-build")
    let config = sample(values)
    XCTAssertEqual(config.httpURL(path: "/health")?.absoluteString, "https://intercom.example.com/health")
    XCTAssertEqual(config.socketAddress, "wss://intercom.example.com")
    XCTAssertEqual(
      config.cancelURL(turnId: "turn-1")?.absoluteString,
      "https://intercom.example.com/v1/turns/turn-1/cancel"
    )
  }

  func testACustomTLSPortStaysInTheURL() {
    let config = sample(IntercomDeployment.Values(
      host: "intercom.example.com",
      httpPort: 8443,
      wsPort: 8443,
      tls: true,
      deviceId: "mac-arthur",
      deviceToken: ""
    ))
    XCTAssertEqual(config.httpAddress, "https://intercom.example.com:8443")
    XCTAssertEqual(config.socketAddress, "wss://intercom.example.com:8443")
  }

  func testAnUnreplacedBuildSettingFallsBackToThisMachine() {
    let values = IntercomDeployment.read([
      "ArthurIntercomHost": "$(ARTHUR_INTERCOM_HOST)",
      "ArthurIntercomHttpPort": "$(ARTHUR_INTERCOM_HTTP_PORT)",
      "ArthurIntercomTLS": "$(ARTHUR_INTERCOM_TLS)",
      "ArthurDeviceId": "$(ARTHUR_DEVICE_ID)",
      "ArthurDeviceToken": "$(ARTHUR_DEVICE_TOKEN)",
    ])
    XCTAssertEqual(values.host, "127.0.0.1")
    XCTAssertEqual(values.httpPort, 8090)
    XCTAssertEqual(values.wsPort, 8093)
    XCTAssertFalse(values.tls)
    XCTAssertEqual(values.deviceId, "mac-arthur")
    XCTAssertEqual(values.deviceToken, "")
  }

  func testTheBuildTokenWinsAndAnEmptyOneKeepsTheLocalFile() {
    let deployed = IntercomDeployment.Values(
      host: "127.0.0.1", httpPort: 8090, wsPort: 8093, tls: false,
      deviceId: "mac-arthur", deviceToken: "from-the-build"
    )
    XCTAssertEqual(
      IntercomDeployment.resolve(deployed: deployed, jsonToken: "from-json", override: nil).deviceToken,
      "from-the-build"
    )
    var empty = deployed
    empty.deviceToken = ""
    XCTAssertEqual(
      IntercomDeployment.resolve(deployed: empty, jsonToken: " from-json ", override: nil).deviceToken,
      "from-json"
    )
  }

  func testADebugOverrideReplacesTheBuildHost() {
    let deployed = IntercomDeployment.local
    let overridden = IntercomDeployment.resolve(
      deployed: deployed,
      jsonToken: "",
      override: IntercomDeployment.Override(
        host: "https://other.example:8443",
        httpPort: 8443,
        wsPort: 8443,
        tls: true,
        deviceId: "hallway"
      )
    )
    XCTAssertEqual(overridden.host, "other.example")
    XCTAssertTrue(overridden.tls)
    XCTAssertEqual(overridden.httpPort, 8443)
    XCTAssertEqual(overridden.deviceId, "hallway")
  }

  private func sample(_ values: IntercomDeployment.Values) -> ClientConfig {
    ClientConfig(
      configPath: "",
      host: values.host,
      httpPort: values.httpPort,
      wsPort: values.wsPort,
      tls: values.tls,
      deviceToken: values.deviceToken,
      deviceId: values.deviceId,
      sessionDb: "",
      sampleRate: 24000
    )
  }
}
