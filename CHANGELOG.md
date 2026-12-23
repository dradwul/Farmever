# Changelog

All notable changes to Farmever are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-23

### Added

- Session loot list (bag icon or `/fmv loot`): items looted, quantity, vendor value, estimated auction house value and
  which one pays more. It starts over with each session and survives `/reload`.
- Auction prices from Auctionator when it is installed, after an assumed 5% cut. The tooltip shows the age of the price.
- Project website for GitHub Pages (`docs/index.html`), served from the `docs` folder of `main`.
- Trackers can define a `color` for their column title and tab.

### Changed

- The TOC also lists interface 16002, for patch 1.60.2.
- The XP column title and XP tab are turquoise instead of gold.
- The website has a game-style design: an item tooltip lists the features, and everything fits on one screen. It
  uses a clean system font and flat, modern buttons.

## [0.1.1] - 2026-12-17

Fixes from a code review before the first in-game test.

### Fixed

- Collapsing no longer moves the header when the frame is still at its default position. The default position is
  now anchored by the top edge.
- The loading screen of a `/reload` no longer counts as farming time.
- "Best zone" shows longer zone names in full. Labels take only the width they need, and columns are slightly wider.
- Right-clicking the addon compartment entry opens the settings on current clients, which pass the mouse button
  inside a table.
- If the zone is unknown right after login, it is looked up again on the next gain or refresh.
- Malformed session log entries in saved data are dropped instead of breaking `/farmever log`.

### Changed

- The session log is no longer wiped at login when "Reset history each session" is on. Every finished session is
  logged, and only "Reset session and history" clears the log.

## [0.1.0] - 2026-12-16

First release for World of Warcraft: Forever (interface 16001).

### Added

- Compact, movable main frame:
  - The header shows the session clock and has reset, settings and collapse buttons.
  - The body is click-through, and the frame is clamped to the screen.
  - The position is saved by the top-left corner and can be locked.
- Gold tracker: session gold earned, net change (off by default), gold per hour, total, average per hour, best zone
  and best zone rate.
- XP tracker: session XP, XP per hour, time to level, total, average per hour, best zone and best zone rate. It hides
  automatically at max level or when XP gain is disabled.
- Tabs to view Gold, XP, or both side by side. Tabs are hidden when only one tracker is active.
- Per-zone tracking of gains and active time. A zone needs at least 5 minutes of tracked time before it can be the
  best zone.
- Over-time history with totals and averages, and a log of the last 50 sessions per character (`/farmever log`).
- Sessions reset at every login, while `/reload` keeps the running session.
- "Reset history each session" option, on by default.
- Compact settings dropdown (MenuUtil): visible lines, font (built-in fonts plus LibSharedMedia fonts when another
  addon provides the library), font size, background opacity, history reset option, position lock and version info.
- Slash commands `/farmever` and `/fmv`, and an addon compartment entry (left-click toggles the frame, right-click
  opens the settings).
- Modular tracker registry, so new trackers (for example reputation) only need one new file.

### Security

- No dynamic code execution, no secure frames, no chat or addon messages, and no combat log access.
- Restricted ("secret") values are skipped, and events the client does not know are never registered.
