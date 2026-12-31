# PWR Outlet

iPhone app that calculates and renders a quarter-hour shift receipt offline.

Slice 1 builds the pure Swift core (`OutletCore`) and a minimal preview screen. It does not talk to a network, a stats site, or a printer.

## Requirements

- Swift 5.9 or later
- Linux is enough for the core tests
- Xcode 15 or later and iOS 17 or later to open the preview app

## Tests

```bash
swift test
scripts/brand_scan.sh Sources
scripts/brand_scan.sh App
```

The renderer uses bundled DejaVu Sans Bold, Noto Emoji, and stb_truetype, so the same tests run on Linux without Xcode.

## iOS preview

Regenerate the Xcode project after source changes:

```bash
python3 scripts/generate_project.py
```

Open `PWROutlet.xcodeproj`. The preview screen renders the synthetic fixture receipt at a chosen width from 256 to 832 dots. Bundle ID: `app.pizzapal.pwroutlet`.

Unsigned device build:

```bash
xcodebuild -project PWROutlet.xcodeproj -scheme PWROutlet -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath /tmp/pwroutlet-ios CODE_SIGNING_ALLOWED=NO build
```

## Layout

- `Sources/OutletCore` — P1 calculation, receipt text, 1-bit renderer
- `Sources/CStbTrueType` — vendored TrueType rasterizer
- `App/PWROutlet` — SwiftUI preview
- `Tests/OutletCoreTests` — fixture and Done-when checks
- `docs/build-notes/L-080-1.md` — slice 1 build note
