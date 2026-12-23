# Casita for iPhone

Light SwiftUI interface for [casita-be](https://github.com/willylatorre/casita-be), targeting iOS 17+. Warm off-white surfaces, pastel sage selections, dark green controls and system fonts. Built-in demo data lets you explore the house without a gateway.

## Run on a Mac

Install Xcode and XcodeGen. Run `xcodegen generate`, open `Casita.xcodeproj`, select the Casita scheme and choose an iPhone simulator. For a physical phone, select a development team and a unique bundle identifier. GitHub Actions builds the simulator target without signing, launches the demo, runs Keychain and home metadata lifecycle tests, and uploads dashboard screenshots and build/test logs.

## Explore

- **Home** shows room readings and device states. Tap a room to filter, a switch for power, or the device name for details and favorites. All rooms shows the living room and bedroom readings side by side. Tap a temperature for trends.
- **Rooms** opens a room on the dashboard. Tap Manage home to create or rename rooms, find devices (including unassigned devices and sensors), change their display names, or assign/unassign them. Device details also offer Edit name and room. Metadata uses the gateway's persistent registry and is shared by household members; favorites remain per user. Pull to refresh to see changes made on another phone. The offline demo keeps edits only in memory. Room deletion is not exposed. **Trends** switches between temperature and humidity with 24-hour and 7-day charts. Demo charts are synthetic.
- **Routines** previews rules in the offline demo. Connect the backend simulator to execute daily UTC schedules and Celsius thresholds. This editor supports power actions only. Rules reset with the simulator.
- **Nerd** is an optional tab for gateway diagnostics from /v1/status. Use the sliders on Home to enable it on this iPhone. This is a display preference.
- **Ask Casita** opens from the speech bubble. Connect to a gateway configured with OPENAI_API_KEY and OPENAI_MODEL. Each send shares your message, up to six recent messages and current device names, rooms, identifiers and states with OpenAI through the gateway. Responses stream progressively with a stop button. Partial text is provisional and never adds an action card or enters history. Only a complete validated result becomes a chat turn; older gateways without the stream endpoint use the existing non-streaming chat. The transcript lives in memory until dismissal. Review light and switch changes before applying. Commands run sequentially and stop at the first error.

## Connect

Start the backend with DEVICE_MODE=simulator for the virtual household. Open Settings from Home and enter the gateway URL and your individual bearer token. Use http://localhost:3000 on the iOS simulator with a Mac-hosted gateway, or a private HTTPS endpoint on a phone. Unencrypted HTTP is limited to loopback and .local development hosts. After a successful connection, the gateway URL and token are stored together in the iOS Keychain (accessible while unlocked, device-only, no iCloud sync). Casita reconnects when launched or brought to the foreground without a current session. A failed restoration shows an explicit error and leaves the demo available. Use Settings → Forget gateway and return to demo to remove credentials. Each phone should use its own household token.

```mermaid
flowchart LR
    Phone[Casita SwiftUI] --> Demo[Offline fixtures]
    Phone <-->|Home catalog, SSE, commands, history| Gateway[Casita gateway]
    Gateway --> Sim[Virtual home]
    Gateway --> HA[Home Assistant]
    Gateway -.->|Optional questions and plans| AI[OpenAI Responses API]
```

The dashboard uses the gateway's capability catalog. Only the simulator exposes the additional media and color actions. Camera tiles show availability. Video streaming, push notifications, TestFlight distribution and hardware validation remain future work.
