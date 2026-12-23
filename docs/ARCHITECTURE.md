# Architecture

Farmever is a single addon folder with a small set of modules. They share one private namespace (`local _, ns = ...`),
so modules never read each other's state through globals.

## Target client

| Item | Value |
| --- | --- |
| Client | World of Warcraft: Forever (modern Mainline UI and API, game type "Camelot") |
| TOC interface | `16001, 16002` (patch 1.60.x). Check in game with `/dump select(4, GetBuildInfo())` |
| Max level | 60 |
| Restrictions | Midnight-style addon limits: restricted "secret" values in combat, no combat log for addons |

## Files and load order

| File | Responsibility |
| --- | --- |
| `Farmever.toc` | Metadata, saved variables, load order |
| `Core/Init.lua` | Namespace, module lifecycle, event dispatch, internal messages, saved variable defaults |
| `Core/Util.lua` | Formatting, safe math (`Rate`, `Clamp`), secret-value guard, font list |
| `Core/History.lua` | Over-time totals, per-zone totals, best zone, session log |
| `Core/Session.lua` | Running session, active-time accounting, zone changes, resets, stats for the UI |
| `Core/Loot.lua` | Session loot counts (`CHAT_MSG_LOOT`), vendor prices, Auctionator prices |
| `Trackers/Registry.lua` | Tracker registry and shared tracker behaviour (`TrackerMixin`) |
| `Trackers/Gold.lua` | Gold tracker (`PLAYER_MONEY`) |
| `Trackers/XP.lua` | XP tracker (`PLAYER_XP_UPDATE`, `PLAYER_LEVEL_UP`) |
| `UI/MainFrame.lua` | Frame, header, tabs, columns, layout and refresh |
| `UI/LootWindow.lua` | Loot list attached to the main frame, refreshed only on changes |
| `UI/SettingsMenu.lua` | Settings dropdown built with `MenuUtil` |
| `Core/Commands.lua` | Slash commands and addon compartment function (loaded last) |

## Lifecycle

1. **File load.** Modules and trackers register themselves. No game data is read yet.
2. **`ADDON_LOADED`.** Saved variables are merged with the defaults and sanitized. Then each module's `OnInitialize`
   runs.
3. **First `PLAYER_ENTERING_WORLD`.** Each module's `OnEnable(isReload)` runs:
   1. `Session` starts a new session on login, or restores the stored one on `/reload` (the loading time is not
      counted). On login it logs the previous session, then either adds it to the totals or clears the totals,
      depending on the setting.
   2. `Session` enables every tracker.
   3. `UI` builds the frame.
4. **`PLAYER_LOGOUT`.** `Session:Flush()` stores the final active time.

## Event and message flow

```
game event -> ns event dispatcher -> tracker -> ns.Session:AddGain(id, amount)
                                                 -> FARMEVER_DATA_UPDATED -> UI:Refresh()
tracker on/off            -> FARMEVER_TRACKERS_CHANGED -> UI:Layout()
settings menu change      -> FARMEVER_SETTINGS_CHANGED -> UI:ApplySettings()
own loot message          -> FARMEVER_LOOT_UPDATED -> LootWindow:Refresh()
manual reset              -> FARMEVER_SESSION_RESET -> LootWindow:Refresh()
1 s ticker (frame visible) -> UI:Refresh()
```

- One hidden frame handles every game event.
- An event is registered only while at least one handler needs it. For example, `PLAYER_XP_UPDATE` is unregistered
  at max level.
- Events the client does not know (checked with `C_EventUtils.IsEventValid`) are skipped.
- `UI:Refresh()` only sets text from cached values. Apart from `time()`, it makes no game API calls.

## Data model

`FarmeverCharDB.session` (the running session):

```lua
{
  start = <epoch>, lastFlush = <epoch>, zone = "Elwynn Forest",
  trackers = {
    gold = { amount = <copper earned>, seconds = <active>, net = <copper>, zones = { [zone] = { amount, seconds } } },
    xp   = { amount = <xp>, seconds = <active>, zones = { ... } },
  },
}
```

The session also holds `loot = { [itemID] = { count = n } }`. Names and prices are looked up, not saved.

`FarmeverCharDB.history`:

```lua
{
  trackers = { gold = { amount, seconds, zones = { [zone] = { amount, seconds } } }, xp = { ... } },
  log = { { start = <epoch>, duration = <seconds>, amounts = { gold = n, xp = n } }, ... }, -- max 50
}
```

- **Time accounting.** `Session:Flush()` adds the time since the last flush to every *active* tracker and to its
  current zone. It runs before a zone change, before a tracker turns on or off, on each refresh and at logout.
  So XP time stops counting at max level, and zone time is exact.
- **Rates.** `Util.Rate(amount, seconds)` returns `amount / max(seconds, 60) * 3600`, and 0 for no gain.

## Adding a tracker (example: reputation)

1. Create `Trackers/Reputation.lua`:

   ```lua
   local _, ns = ...
   local Rep = ns.Trackers:NewTracker({
       id = "rep", label = "Rep", order = 30,
       color = { 0.4, 0.8, 0.4 }, -- optional, column title and tab colour (default gold)
       lines = {
           { key = "session", label = "Session", default = true },
           { key = "rate", label = "Per hour", default = true },
           { key = "bestZone", label = "Best zone", default = false },
       },
   })

   function Rep:Enable()
       self.active = true
       ns:RegisterEvent("UPDATE_FACTION", self, self.OnFactionUpdate)
   end

   function Rep:OnFactionUpdate()
       -- work out the gain, then:
       -- ns.Session:AddGain(self.id, gained)
   end
   ```

2. Add the file to `Farmever.toc` after `Trackers\XP.lua`.

The session, history, best zone, tabs, columns, visible-line settings and session log all pick it up automatically.
The common line keys are `session`, `rate`, `total`, `avg`, `bestZone` and `bestRate`. For any other key, implement
`GetCustomLineValue(key, stats)`.

## Rules for contributions

- Never use `loadstring`, `RunScript` or any other dynamic code execution.
- Never create secure or protected frames, and never automate game actions.
- Never send chat or addon messages.
- Check every value from the game with `Util.IsSecret`, and check its type, before doing arithmetic on it.
- Prefer events over polling. If a timer is needed, keep it to a single one that runs only while it matters.
- Every release updates `## Version` in the TOC and adds an entry to `CHANGELOG.md`.
