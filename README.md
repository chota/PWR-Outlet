# PWR Outlet

iPhone app that calculates and renders a quarter-hour shift receipt. The field-test builds can look up the store, read PWR Sales, print to receipt printers, and run the in-store toolkit.

Slice 1 builds the pure Swift core (`OutletCore`). L-080-T1 adds the field-test screens. L-080-T1b signs in to PWR with the in-app username and password and reads Sales in the background. Printed and previewed reports use only values read live from PWR in the current session.

## Requirements

- Swift 5.9 or later
- Linux is enough for the core tests
- Xcode 15 or later and iOS 17 or later to open the app

## Tests

```bash
swift test
scripts/brand_scan.sh Sources
scripts/brand_scan.sh App
```

The renderer uses bundled DejaVu Sans Bold, Noto Emoji, and stb_truetype, so the same tests run on Linux without Xcode.

## iOS app

Regenerate the Xcode project after source changes:

```bash
python3 scripts/generate_project.py
```

Open `PWROutlet.xcodeproj`. Bundle ID: `app.pizzapal.pwroutlet`. Signing is Automatic; pass `DEVELOPMENT_TEAM` at build time. See `docs/build-notes/L-080-T1.md`, `docs/build-notes/L-080-T2.md`, and `docs/build-notes/L-080-T3.md`.

## Layout

- `Sources/OutletCore` — P1 calculation, receipt rendering, store lookup, printer drivers, PWR read logic
- `Sources/OutletCore/NetworkHosts.swift` — host and URL constants only
- `Sources/CStbTrueType` — vendored TrueType rasterizer
- `App/PWROutlet` — SwiftUI field-test screens
- `Tests/OutletCoreTests` — Linux `swift test` checks
- `Tests/PWROutletAppTests` — Simulator XCTest for Keychain storage, Read Sales disable, and no visible web view
- `Tests/PWROutletUITests` — Simulator UI test that taps a number-pad field, Done, and a tab
- `docs/build-notes/L-080-1.md` — slice 1 build note
- `docs/build-notes/L-080-T1.md` — field-test build note
- `docs/build-notes/L-080-T2.md` — on-demand reports build note
