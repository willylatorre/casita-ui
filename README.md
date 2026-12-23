# casita-ui

Native SwiftUI iPhone prototype (iOS 17+). Backend: https://github.com/willylatorre/casita-be.

## How the app connects to your home

The SwiftUI app talks to the Casita API, not directly to individual smart-home products. Home Assistant provides the hardware integrations behind the gateway.

```mermaid
flowchart TD
    subgraph Phones["Household iPhones"]
        A["Casita - iPhone 1"]
        B["Casita - iPhone 2"]
    end
    A -->|Authenticated API| G["Casita gateway"]
    B -->|Authenticated API| G
    subgraph Home["Home network - Raspberry Pi 5 planned"]
        G --> HA["Home Assistant"]
        HA <-->|LAN| Lights["Hue lights and Kasa plugs"]
        M1["SwitchBot Meter Plus - Living room"] -->|BLE| HA
        M2["SwitchBot Meter Plus - Bedroom"] -->|BLE| HA
    end
    A -.->|Future HTTPS| Cloud["Hetzner cloud API - planned"]
    B -.->|Future HTTPS| Cloud
    Cloud -.->|Future private synchronization| G
```

The gateway API exists in [casita-be](https://github.com/willylatorre/casita-be); the Pi installation, cloud relay and individual household accounts are not yet implemented or verified. The current client uses a shared, session-only bearer token. Use an encrypted private connection or HTTPS for remote access.

### Current client data flow

```mermaid
sequenceDiagram
    actor User
    participant UI as SwiftUI prototype
    participant API as Casita API
    User->>UI: Enter gateway URL and token
    UI->>API: GET /v1/devices
    API-->>UI: Light states
    UI-->>User: Show lights
    User->>UI: Toggle light
    UI->>API: POST /v1/devices/:id/control
    API-->>UI: Command accepted
    UI->>API: GET /v1/devices
    API-->>UI: Latest light states
    UI-->>User: Refresh displayed state
```

### Develop without the Pi

```mermaid
flowchart LR
    Xcode["Xcode / iOS simulator"] -->|Gateway URL + token| API["casita-be on Mac"]
    API --> Mock["Mock devices"]
```

The backend also exposes temperature, humidity, switches and server-sent events. The current client only consumes the light API; those additional capabilities will be connected in a later engineering milestone. Visual design is intentionally deferred until the dedicated UI design session.

## Run
Install Xcode and XcodeGen on macOS (brew install xcodegen), then run xcodegen generate and open Casita.xcodeproj. Select your development team in Signing & Capabilities and run on a simulator or iPhone. Change the bundle identifier if necessary.

Start casita-be in mock mode. In the app, open Settings, enter the gateway URL and CASITA_TOKEN, and tap Connect. For local HTTP development use a resolvable .local hostname; for remote access use HTTPS. The token is intentionally session-only until Keychain storage is implemented.

## Implemented
Device list, availability, light toggle, pull-to-refresh, gateway settings, basic errors.

## Not yet implemented
Persistent secure credentials, brightness control UI, live events, room grouping, notifications, widgets, TestFlight, and real-device testing. Xcode build has not been verified.
