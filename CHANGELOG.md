# Changelog

All notable changes to EVE ETA are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
uses [Semantic Versioning](https://semver.org/).

## [1.0.1] - 2026-12-30

### Added
- In-game overlay: a thin, see-through ETA strip that floats on top of the game, including
  full-screen EVE.
  - Styled to sit under the game's Route panel, showing the ETA, arrival time (local and EVE)
    and the align/warp/gate split.
  - Drag it into place, and pick its width and background opacity. It remembers where you
    put it.
  - Lock it to make it click-through.
  - Global hotkeys that work while the game has focus: **⌃⌥E** shows or hides the overlay,
    **⌃⌥L** locks or unlocks it.
  - Also available from the View menu (⌥⌘O) and the toolbar.
  - It's a separate window and never touches the game client.
  - Thanks to Vitaly [SLX] for the idea of placing it under the in-game Route panel.

## [1.0.0] - 2026-12-30

First release: a native macOS app that estimates how long a trip through New Eden will take.

### Route planning
- Origin and destination fields that suggest k-space system names as you type.
- Autopilot route from EVE's public ESI API, with *Shortest*, *Prefer safer* and
  *Prefer less secure* options.
- Swap button to reverse the trip.
- The route recalculates automatically whenever the origin, destination, route type or start
  point changes.

### Travel time estimate
- Warp times use EVE's three-phase warp model: exponential acceleration, cruise at max warp
  speed, then deceleration down to drop-out speed. Short warps that never reach full speed are
  handled, and hops under 150 km count as no warp.
- In-system warp distances are measured gate to gate, using real stargate positions.
- The ETA takes into account:
  - warp speed
  - align time
  - max velocity
  - average time spent jumping through each gate
- Optional warp to the first gate in the origin system and to the star in the destination
  system.
- Summary of total travel time, arrival time in local and EVE (UTC) time, jumps, total
  distance, and how much time goes to aligning, warping and gates.
- A row per system with security status (in the game's colors), warp distance, align, warp
  and gate times, leg total and elapsed time.
- Ship presets for common hull classes, from Shuttle to Jump Freighter.

### EVE Online login (optional)
- Log in with EVE Online SSO (PKCE, so no client secret). Login opens in your browser, a
  temporary local server receives the redirect, and a confirmation page tells you when you can
  close the tab.
- The login token is stored in the macOS Keychain and refreshed automatically.
- *Use My Location* sets the origin to your character's current system.
- The first warp is measured from your station or citadel when docked, from your arrival gate
  after a jump, and from the star otherwise.
- Shows your current ship and fills in the hull's base warp speed, align time and max
  velocity whenever you switch ships.
- *Follow my location* re-checks every 15 seconds and updates the route and ETA as you
  travel.
- *Set Destination in EVE* sends the destination to your in-game autopilot, replacing
  existing waypoints.

### Interface
- Compact mode (⇧⌘C): a small window with travel time, arrival time, jumps and the
  align/warp/gate split, with an optional keep-on-top pin that also floats over a full-screen
  game.
- Ship and Travel sections collapse to a one-line summary. They start collapsed and the app
  remembers their state.
- Light and dark mode, an app icon in a New Eden HUD style, and the version number in the
  window title.
- Settings, route and login persist between launches.
- Static universe data is cached on disk, with *File → Clear Universe Cache* to reset it.

### Distribution
- Universal app (Apple Silicon and Intel) for macOS 14 or later.
- `release.sh` packages the app as a drag-to-install DMG, with optional Developer ID signing
  and notarization.

[1.0.1]: https://github.com/manfred-ackermann/EVE-ETA/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/manfred-ackermann/EVE-ETA/releases/tag/v1.0.0
