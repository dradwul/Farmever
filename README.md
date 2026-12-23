# Farmever

A small, discreet farming tracker for **World of Warcraft: Forever**. It shows gold and XP per session and per hour,
remembers where you farm best, and stays out of the way.

*Farmever = Farm + Forever.* Website: <https://dradwul.github.io/Farmever/>

## Features

- **Compact frame.** Movable, clamped to the screen, click-through body. Collapse it so only the header shows.
- **Gold and XP side by side**, or one at a time with the tabs (`Gold`, `XP`, `Both`).
- **XP hides itself at max level** (60 on Forever) or when XP gain is disabled, and comes back if that changes.
- **Session values:** gold earned, net gold change, gold per hour, XP gained, XP per hour, time to level.
- **Over-time values:** totals and average per hour across logged time.
- **Best zone:** the zone with the best gold/hour and the best XP/hour.
- **Session loot list** (bag icon or `/fmv loot`). It shows what you looted, how many, the vendor value and an estimated
  auction house value, and tells you which one pays more. Auction prices need the
  [Auctionator](https://www.curseforge.com/wow/addons/auctionator) addon.
- **Reset button** in the header. Left-click starts a new session, right-click offers "Reset session and history".
- **Compact settings dropdown** (gear icon or right-click the header). It holds the font, font size, visible lines,
  background opacity, "Reset history each session", position lock and the version.
- **Light on resources.** Few events, no `OnUpdate` loop, and the display updates once per second only while the
  frame is visible.

## Requirements

- World of Warcraft: Forever client, interface `16001` or `16002` (patch 1.60.x).

## Installation

1. Copy or clone this repository into a folder named `Farmever` in your Forever AddOns directory:
   `World of Warcraft\_forever_\Interface\AddOns\Farmever\`
2. Make sure `Farmever.toc` sits directly inside that folder.
3. Start the game, or type `/reload`, and enable **Farmever** in the AddOns list.

### Testing in game

1. Clone the repository straight into the AddOns folder:
   `git clone <repo-url> "World of Warcraft\_forever_\Interface\AddOns\Farmever"`
2. In game, turn on Lua error messages with `/console scriptErrors 1`.
3. Go through [docs/TESTING.md](docs/TESTING.md). After a `git pull`, type `/reload` to load the changes. Changes to the TOC file need a game restart.

## Usage

| Action | How |
| --- | --- |
| Move the frame | Drag the header, unless the position is locked |
| Collapse or expand | `-` / `+` button in the header |
| Settings | Gear button, or right-click the header |
| New session | Left-click the reset button |
| Reset session and history | Right-click the reset button |
| Show or hide | `/farmever`, or the addon compartment button by the minimap |

### Slash commands

`/farmever` or `/fmv`, followed by:

| Command | Effect |
| --- | --- |
| *(nothing)* | Show or hide the frame |
| `show`, `hide` | Show or hide the frame |
| `config` | Open the settings menu |
| `loot` | Show or hide the session loot list |
| `reset` | Start a new session (the old one goes into history) |
| `resetall` | Clear the session and all history for this character |
| `lock`, `unlock` | Lock or unlock the frame position |
| `resetpos` | Move the frame back to its default position |
| `log` | Print the last 10 finished sessions in your chat frame |
| `help` | List the commands |

## How tracking works

- **Session.** A new session starts at every login. A `/reload` keeps the running session.
- **Gold earned.** Every increase in your money counts: loot, vendor sales, quest rewards, mail and auction income.
  Spending (repairs, purchases) does not reduce *earned* gold. It shows up in the optional **Net** line.
- **XP.** Gains are counted per `PLAYER_XP_UPDATE`, including the rollover when you level up.
- **Per-hour rates** use the time each tracker has been active. During the first minute the rate is divided by at
  least 60 seconds, so the first gain does not show an inflated number.
- **Zones.** Gains and time are attributed to the current zone (`GetRealZoneText`; dungeons count as their own zone).
  A zone needs at least **5 minutes** of tracked time before it can be the best zone.
- **History.** Totals, averages and best zones combine the current session with earlier sessions:
  - *Reset history each session* **on** (the default): history covers the current login only. Manual resets within
    the login still add up.
  - *Off*: history keeps adding up across logins until you reset it.
  - The setting takes effect at the next login.
- **Loot list.** Counts your own loot messages and starts over with each session. Quest rewards, mail and purchases are
  not counted. The auction value is the last price Auctionator saw, minus an assumed 5% cut and without the deposit, so
  treat it as an estimate. Loot value is never added to *Gold per hour*, because the money is counted when you sell.
  The game may hide loot messages from addons inside instances.
- **Session log.** Up to 50 finished sessions per character are kept and can be printed with `/farmever log`.
  The log is kept regardless of *Reset history each session* and is only cleared by "Reset session and history".

## Saved data

| Variable | Scope | Contents |
| --- | --- | --- |
| `FarmeverDB` | Account | Settings (frame position, font, opacity, visible lines, view) |
| `FarmeverCharDB` | Character | Running session, history and session log |

## Addon policy and safety

Farmever only reads and displays your own character's data.

- No `loadstring` or any other dynamic code execution.
- No secure or protected frames, and no automation of any game action.
- It never sends chat or addon messages, and it does not read the combat log.
- Values the client marks as restricted ("secret values") are skipped, never computed on.
- It defines only a few globals: its saved variables, its main frame, its slash command and its addon compartment
  function.
- It is free and open, and contains no advertising or donation prompts, in line with Blizzard's UI Add-On Development
  Policy.

## Development

The code is split into core services, trackers and UI. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the
module layout and how to add a new tracker (for example reputation). [docs/TESTING.md](docs/TESTING.md) has the
in-game test checklist. Every release is described in [CHANGELOG.md](CHANGELOG.md).
