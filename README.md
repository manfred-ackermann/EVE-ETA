# EVE ETA

Native macOS (SwiftUI) travel-time calculator for EVE Online.

Pick an origin and destination system. The app fetches the autopilot route and every
stargate position from EVE's public ESI API. It then works out an ETA from your ship's
warp speed, align time and your average time per gate.

## Install

1. Download the latest **EVE-ETA-x.y.z.dmg** from
   [Releases](https://github.com/manfred-ackermann/EVE-ETA/releases). It's a universal app for
   Apple Silicon and Intel and needs macOS 14 or later.
2. Open the DMG and drag **EVE ETA** into **Applications**.
3. **First launch:** EVE ETA isn't notarized by Apple yet, so macOS blocks it the first time:
   1. Open EVE ETA once. macOS will say it can't be opened.
   2. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
   3. Confirm with **Open**. After that it opens normally.

   Or remove the quarantine flag in Terminal:
   `xattr -dr com.apple.quarantine "/Applications/EVE ETA.app"`

To log in with your EVE character, click **Log in with EVE Online** in the sidebar
(see [Logging in](#logging-in-with-eve-online-optional) below).

## In-game overlay

Toggle **View → Overlay**, click the toolbar's overlay button, or press **⌃⌥E**, even while
EVE has focus. A thin ETA strip floats on top of the game, including full-screen EVE. It's
styled to sit right under the game's own Route panel, adding what that panel lacks: the ETA,
the arrival time (local and EVE) and the align/warp/gate split.

* **Unlocked:** drag it into place, and set its width (to match your Route panel) and
  background opacity.
* **Locked (⌃⌥L):** it turns click-through, so mouse clicks go straight to the game.

The overlay is a separate window on top of the game. It never reads, injects into or modifies
the EVE client.

## Build & run

```sh
./build-app.sh          # → build/EVE ETA.app
open "build/EVE ETA.app"
swift test              # unit tests (if it reports a missing TestingMacros plugin, just re-run)
EVEETA_LIVE=1 swift test   # also hits the real ESI API (Jita → Amarr)
./Scripts/make-icon.sh  # regenerate Assets/AppIcon.icns from Scripts/make-icon.swift
```

Requires macOS 14+. Builds with just the Xcode Command Line Tools.

## Releasing

```sh
./release.sh 1.0.0      # → dist/EVE-ETA-1.0.0.dmg (universal: Apple Silicon + Intel)
```

The DMG contains the app and an Applications shortcut; upload it to a GitHub release.
Without arguments the version comes from the latest git tag (`v1.2.0` → `1.2.0`).

The app is only signed locally (ad-hoc), so downloaded copies need the first-launch steps
from [Install](#install). With an Apple Developer account,
set `SIGN_IDENTITY` and `NOTARY_PROFILE` (see `release.sh`) for a signed, notarized build that
opens without warnings.

## Logging in with EVE Online (optional)

Logging in lets the app read your current system, where you're docked, and your ship:

* **Origin:** set to your current system automatically.
* **First warp:** measured from your station or structure when docked. After a jump, it's
  measured from the gate you arrived on. Otherwise it falls back to the star.
* **Ship stats:** when you switch ships, the hull's base warp speed, align time and max
  velocity fill in automatically. Adjust them to match your fitting window.
* **Set Destination in EVE:** sends the app's destination to your in-game autopilot
  (replacing existing waypoints).
* **Follow my location:** re-checks every 15 s, so the ETA updates as you travel.

Click **Log in with EVE Online** and authorize in your browser. The app logs in through
its own registered EVE application with PKCE (the Client ID is in `Sources/ETACore/EVESSO.swift`),
so no client secret is involved. During login, a temporary server on
`http://localhost:51735/callback` receives EVE's redirect. It accepts local connections only
and shuts down right after. The callback URL registered for the application must match it.

The refresh token is stored in your macOS Keychain. After rebuilding the app, macOS may
ask once whether EVE ETA may read it, because the ad-hoc signature changes.

## How the ETA is calculated

For each system on the route:

| System      | Counted                                                        |
|-------------|----------------------------------------------------------------|
| Origin      | align + warp star → departure gate (optional), then gate time  |
| Transit     | align + warp arrival gate → departure gate, then gate time     |
| Destination | optionally align + warp arrival gate → star                    |

Warp time uses the game's three-phase model (`Sources/ETACore/WarpMath.swift`):
* exponential acceleration at *k* = warp speed (AU/s)
* cruise at *k* AU/s
* exponential deceleration at *j* = min(k/3, 2) down to the drop-out speed

Hops under 150 km aren't warpable, so they count as zero warp.

Universe data is cached in `~/Library/Application Support/EVE-ETA`. Clear it via
File → Clear Universe Cache.
