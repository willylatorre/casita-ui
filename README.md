# casita-ui

Native SwiftUI iPhone prototype (iOS 17+). Backend: https://github.com/willylatorre/casita-be.

## Run
Install Xcode and XcodeGen on macOS (brew install xcodegen), then run xcodegen generate and open Casita.xcodeproj. Select your development team in Signing & Capabilities and run on a simulator or iPhone. Change the bundle identifier if necessary.

Start casita-be in mock mode. In the app, open Settings, enter the gateway URL and CASITA_TOKEN, and tap Connect. For local HTTP development use a resolvable .local hostname; for remote access use HTTPS. The token is intentionally session-only until Keychain storage is implemented.

## Implemented
Device list, availability, light toggle, pull-to-refresh, gateway settings, basic errors.

## Not yet implemented
Persistent secure credentials, brightness control UI, live events, room grouping, notifications, widgets, TestFlight, and real-device testing. Xcode build has not been verified.
