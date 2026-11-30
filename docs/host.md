# Always-on Intercom host

Run Intercom and Arbiter on one dedicated machine that stays up. Desks
(Mac, iPhone, iPad) and the hallway button talk to that host. Keep speech
binaries and models on the same box — Whisper and Kokoro are local.

## Layout

| Process | Default | Notes |
|---------|---------|-------|
| `arbiter --api` | `:8080` | Reasoning; Intercom needs `arbiter_token` |
| `intercom --config intercom.json` | HTTP `:8090`, WS `:8093` | Spawns warm Whisper `:8092` and Kokoro `:8091` unless those URLs are set |

Use a stable LAN hostname or IP. Firmware and Remote desk builds must not
point at `127.0.0.1` on the wrong machine. Put TLS and auth on a reverse
proxy in front of 8090/8093 for anything off the trusted LAN; see Remote
desk notes below.

## Config checklist

1. Copy `config/intercom.example.json` → `intercom.json` (gitignored).
2. Set `arbiter_token`, `device_token`, and Whisper / Kokoro paths.
3. Keep `config/arthur.agent.json` next to `intercom.json`, or set
   `agent_def`.
4. `listen_host` of `0.0.0.0` if desks and firmware reach this host over
   the LAN; otherwise leave loopback and terminate TLS on the proxy.

## systemd (Linux)

```ini
# /etc/systemd/system/arbiter.service
[Unit]
Description=Arbiter API
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=arthur
WorkingDirectory=/home/arthur/arbiter
ExecStart=/usr/local/bin/arbiter --api
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
```

```ini
# /etc/systemd/system/intercom.service
[Unit]
Description=Arthur Intercom
After=network-online.target arbiter.service
Wants=network-online.target
Requires=arbiter.service

[Service]
Type=simple
User=arthur
WorkingDirectory=/home/arthur/arthur
ExecStart=/home/arthur/arthur/build/intercom --config /home/arthur/arthur/intercom.json
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl enable --now arbiter intercom
sudo systemctl status intercom
```

## launchd (macOS host)

```xml
<!-- ~/Library/LaunchAgents/com.arthur.intercom.plist -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.arthur.intercom</string>
  <key>ProgramArguments</key>
  <array>
    <string>/Users/you/arthur/build/intercom</string>
    <string>--config</string>
    <string>/Users/you/arthur/intercom.json</string>
  </array>
  <key>WorkingDirectory</key>
  <string>/Users/you/arthur</string>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>/Users/you/Library/Logs/intercom.out.log</string>
  <key>StandardErrorPath</key>
  <string>/Users/you/Library/Logs/intercom.err.log</string>
</dict>
</plist>
```

Load with `launchctl load ~/Library/LaunchAgents/com.arthur.intercom.plist`.
Run Arbiter the same way (separate plist) so it is up before Intercom.

## Health checks

```bash
curl -sS http://127.0.0.1:8090/health
curl -sS http://127.0.0.1:8080/v1/health   # Arbiter; path may vary by install
```

`GET /health` is ready (`200`) when Whisper and Kokoro are up. Arbiter may
still be down — the JSON reports `arbiter.reachable`. A desk polls this
every few seconds and surfaces a short failure string when speech or
Arbiter is unhealthy.

Webhook / home events (doorbell, timer, generic webhook) need the device
bearer and `X-Device-Id`. See [`api.md`](api.md).

## Remote desk and TLS

The Mac **Remote** Xcode configuration talks HTTPS/WSS on port 443. Terminate
TLS on nginx, Caddy, or similar:

- Proxy `/` (HTTP API) to `127.0.0.1:8090`
- Proxy `/v1/stream` (WebSocket) to `127.0.0.1:8093`
- Set `Secrets.xcconfig` host to the public name and enable TLS in the
  Remote xcconfig (already the Remote defaults)

Do not expose bare 8090/8093 to the internet. Keep `device_token` only in
Secrets / `intercom.json`, never in the repo.

## Overnight sanity

- Confirm both units/agents are `active` after reboot.
- One `curl` to `/health` should show whisper + kokoro ready.
- Speak once from the desk; confirm a session row appears in
  `session_db` (default `~/.intercom/sessions.db`).
- Optional morning briefing needs `speakback.briefing` on and at least one
  known device session.
