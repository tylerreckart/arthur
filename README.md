# Arthur

Arthur is my personal silicon assistant. Local-first, on the Mac, iPhone, and iPad, and through an experimental hardware device. Those desks share one Intercom. Each desk keeps its own conversation.

This repository is the voice layer: capture, speech, devices, and the spoken reply. The spoken-agent definition is [`config/arthur.agent.json`](config/arthur.agent.json).

STT and TTS run on the machine that hosts the Intercom daemon. [whisper.cpp](https://github.com/ggerganov/whisper.cpp) transcribes, [Kokoro](https://github.com/hexgrad/kokoro) speaks, and [Arbiter](https://github.com/tylerreckart/arbiter) handles reasoning.

## Components

**Intercom daemon** — HTTP on `:8090` (`POST /v1/utterance`, health, cancel) and a WebSocket hub on `:8093` (`/v1/stream`). It owns STT, TTS, the turn pipeline, device sessions, optional Home Assistant fast-path, and speak-back from Arbiter’s notification stream.

**Desk app** (`macos/Arthur`) — one SwiftUI app for the Mac, iPhone, and iPad. On the Mac it also puts a droplet in the menu bar: click it, hold it, or use the global shortcut to talk. On iPhone and iPad, hold the microphone. Each device is its own conversation. The Mac keeps the device id from the Xcode project. A phone or iPad stores its own id on first launch. During a turn Arthur can search and read the other saved threads. The one that is open stays in the turn itself.

**Hardware device** (`firmware/`, `hardware/`) — a thin audio endpoint. Firmware for an ESP32-S3 (Arduino Nano ESP32 or a board with the same pin map) plus I2S mic (INMP441) and amp (MAX98357A) lives in `firmware/nano-esp32/intercom-endpoint`.

Weather (home via Home Assistant, or any city via Open-Meteo), news (Google News RSS / configured feeds), and markets (Yahoo public quotes) each speak a short line and emit a versioned `{type:surface}` card on the desk WebSocket. Voice-only devices ignore `surface`. See [`docs/api.md`](docs/api.md).

## Build

**Daemon** needs C++20, CMake 3.20+, SQLite3, OpenSSL, and Threads. It fetches cpp-httplib and nlohmann/json.

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
```

**Desk app** (macOS 26+ on Apple Silicon, and iOS 26 / iPadOS 26). Open `macos/Arthur/Arthur.xcodeproj` and pick a Mac, iPhone, or iPad destination. The command-line build is the Mac app:

```bash
macos/Arthur/build.sh
open macos/Arthur/dist/Arthur.app
```

Speech tools are not vendored. Install them separately and point `intercom.json` at the binaries and models:

- [whisper.cpp](https://github.com/ggerganov/whisper.cpp) — `whisper-cli`, `whisper-server`, and `ggml-base.en.bin`
- [Kokoro](https://github.com/hexgrad/kokoro) — `kokoro-tts` plus the ONNX model and voices bundle. Intercom starts [`scripts/kokoro_server.py`](scripts/kokoro_server.py) from that venv unless you already have a server running.

## Configure and run

Run Intercom beside `arbiter --api` on the same host.

```bash
cp config/intercom.example.json intercom.json
# also keep config/arthur.agent.json where agent_def can find it
# (same directory as intercom.json, or set agent_def to config/arthur.agent.json)
```

A local `intercom.json` is gitignored. Set at least:

- `arbiter_token` — Arbiter `atr_…` token (`arbiter_base_url` defaults to `http://127.0.0.1:8080`)
- `device_token` — bearer the wall button and Mac app send (not the Arbiter token)
- `whisper.binary` / `whisper.model` and `kokoro.binary` / `kokoro.model` / `kokoro.voices`

Then:

```bash
./build/intercom --config intercom.json
```

Default ports, all on `listen_host` (example config uses `0.0.0.0`):

| Port | Role |
|------|------|
| 8090 | HTTP: health, utterance, cancel |
| 8093 | WebSocket duplex (set `ws_listen_port` to `0` to disable) |
| 8092 | Warm `whisper-server` (spawned unless `whisper.server_url` is set) |
| 8091 | Warm Kokoro (`scripts/kokoro_server.py`, same for `kokoro.server_url`) |

`GET /health` is ready when Whisper and Kokoro are up; Arbiter may still be down. Set `whisper.use_server` / `kokoro.use_server` to `false` to force the one-shot CLI path.

Optional `home` block: when `ha_base_url` and `ha_token` are set, hallway phrases for lights, scenes, climate, locks, volume, weather at home, timers, and the next alarm skip Arbiter. Optional `news` and `markets` blocks configure RSS feeds and the quote host; both work without API keys (see `config/intercom.example.json`).

**Firmware.** Copy Wi-Fi and token into `firmware/nano-esp32/intercom-endpoint/secrets.h` (gitignored) or edit [`config.h`](firmware/nano-esp32/intercom-endpoint/config.h). `INTERCOM_HOST` must be the LAN address of the Intercom machine — not `127.0.0.1`. WebSocket is on `INTERCOM_WS_PORT` (8093); set it to `0` for HTTP-only. Flash the sketch in `firmware/nano-esp32/intercom-endpoint`. Contract: [`docs/device.md`](docs/device.md).

**Desk.** The host, ports, TLS flag, and device id come from the Xcode project (`macos/Arthur/Config`). Debug and Release talk to `127.0.0.1:8090` / `:8093`. The Remote configuration uses TLS on port 443. Copy `Secrets.xcconfig.example` to `Secrets.xcconfig` (gitignored) to set the server hostname and `ARTHUR_DEVICE_TOKEN`. When that token is empty, the app still reads `device_token` from a local `intercom.json`. Set `ARTHUR_DEVICE_ID` to the hallway device if this Mac should share that conversation. iPhone and iPad store their own id and stay on their own conversation. Run the `Arthur Remote` scheme to build the Mac copy that stays on the server. On the Mac, the default global talk shortcut is ⌥Space (change it under Push to talk). On iPhone and iPad, hold the microphone. Microphone permission is required to speak. Quiet text mode (Arthur menu or Settings → Typing) stops Space from starting push-to-talk on the Mac so the composer is safe to type in; the global shortcut and menu-bar droplet still talk. On iPhone and iPad it keeps the microphone quiet until you hold talk.

## Docs

- [`docs/api.md`](docs/api.md) — HTTP and WebSocket contract, Arbiter mapping, speak-back, Kokoro
- [`docs/device.md`](docs/device.md) — PCM format, PTT flow, ESP32 endpoint, colocation
- [`docs/host.md`](docs/host.md) — always-on Intercom+Arbiter host (systemd/launchd, health, Remote TLS)
- [`config/intercom.example.json`](config/intercom.example.json) — daemon config
- [`config/arthur.agent.json`](config/arthur.agent.json) — spoken-agent definition

## License

Apache-2.0
