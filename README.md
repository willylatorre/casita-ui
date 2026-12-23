# Casita for iPhone

Light SwiftUI interface for [casita-be](https://github.com/willylatorre/casita-be), targeting iOS 17+. Warm off-white surfaces, pastel sage selections, dark green controls and system fonts. Built-in demo data lets you explore the house without a gateway.

## Run on a Mac

Install Xcode and XcodeGen. Run `xcodegen generate`, open `Casita.xcodeproj`, select the Casita scheme and choose an iPhone simulator. For a physical phone, select a development team and a unique bundle identifier. GitHub Actions builds the simulator target without signing, launches the demo, and uploads a dashboard screenshot.

## Explore

- **Home** shows room readings and device states. Tap a room to filter, a switch for power, or the device name for details and favorites. The climate arc depicts a room reading over a 10–30 °C range. Its endpoints clamp visually while the number shows the measurement.
- **Rooms** opens a room on the dashboard. **Trends** switches between temperature and humidity with 24-hour and 7-day charts. Demo charts are synthetic.
- **Routines** previews rules in the offline demo. Connect the backend simulator to execute daily UTC schedules and Celsius thresholds. This editor supports power actions only. Rules reset with the simulator.
- **Nerd** is optional. Use the sliders button on Home and enable Nerd on this iPhone. The coffee counter records manual timestamps in app preferences, independent of gateway sessions. Hiding the tab leaves the log intact. It is a display preference, not an access restriction. No coffee machine commands or automatic telemetry are connected. The gateway panel loads diagnostics from /v1/status.

## Connect

Start the backend with DEVICE_MODE=simulator for the virtual household. Open Settings from Home and enter the gateway URL and your individual bearer token. Use http://localhost:3000 on the iOS simulator with a Mac-hosted gateway, or a private HTTPS endpoint on a phone. Unencrypted HTTP is limited to loopback and .local development hosts. The URL persists. The token stays in memory. Disconnect to restore the offline demo.

```mermaid
flowchart LR
    Phone[Casita SwiftUI] --> Demo[Offline fixtures]
    Phone <-->|Home catalog, SSE, commands, history| Gateway[Casita gateway]
    Gateway --> Sim[Virtual home]
    Gateway --> HA[Home Assistant]
    Phone --> Log[Local coffee log]
```

The dashboard uses the gateway's capability catalog. Only the simulator exposes the additional media and color actions. Camera tiles show availability. Video streaming, push notifications, TestFlight distribution and hardware validation remain future work.
