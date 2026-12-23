# In-game test checklist

Farmever cannot be run outside the game client, so each release is checked by hand on the Forever client.
Enable Lua error display first: `/console scriptErrors 1`.

## Load

- [ ] The addon shows in the AddOns list and is not flagged as out of date (interface 16001 or 16002).
- [ ] There are no Lua errors at login or after `/reload`.
- [ ] The header icons (reset, gear, collapse) render as icons, not as green squares.

## Frame

- [ ] Drag the header: the frame moves, and the position is kept after `/reload` and after relogging.
- [ ] *Lock position* prevents dragging.
- [ ] Collapse and expand: only the header remains, and the header stays in place.
- [ ] Clicks on the frame body pass through to the world.
- [ ] `/farmever`, `/fmv`, and the addon compartment button each show and hide the frame.

## Gold

- [ ] Looting gold raises *Session* and *Per hour*.
- [ ] Selling to a vendor raises *Session*.
- [ ] Repairing does not lower *Session*, but lowers *Net* when that line is enabled.
- [ ] After 5 or more minutes in one zone with income, *Best zone* shows that zone.

## XP (below level 60)

- [ ] Killing a mob raises *Session*, *Per hour* and *Time to level*.
- [ ] Levelling up during a session counts the XP across the level boundary correctly (no huge jump, no loss).
- [ ] Tabs `Gold`, `XP` and `Both` switch views, and `Both` shows the columns side by side.

## XP (level 60)

- [ ] The XP column and the tabs are hidden, and only Gold is shown.

## Sessions and history

- [ ] `/reload` keeps the session clock and values.
- [ ] Relogging starts a new session.
- [ ] With *Reset history each session* on, *Total* equals *Session* after relogging.
- [ ] With it off, *Total* keeps adding up across relogs.
- [ ] Left-clicking reset starts a new session, and *Total* still includes the old one.
- [ ] Right-click reset, then *Reset session and history*: everything goes back to zero.
- [ ] `/farmever log` lists finished sessions.

## Loot list

- [ ] The bag icon and `/fmv loot` open and close the list, and it follows the main frame.
- [ ] Gathering herbs or ore and looting mobs adds the right item and count, also for stacks larger than one.
- [ ] Other players' loot, mail, purchases and quest rewards are not counted.
- [ ] The vendor value matches the item tooltip.
- [ ] Without Auctionator the AH column shows `-`. With it, prices appear after an auction house scan.
- [ ] Hovering a row shows the item tooltip and the age of the price. More than 10 items can be scrolled.
- [ ] `/reload` keeps the list, and a new session clears it.

## Settings menu

- [ ] Font, font size, opacity and visible lines apply immediately.
- [ ] The version is shown greyed out at the bottom of the menu.

## Combat

- [ ] Gaining gold or XP during combat produces no errors (restricted values are skipped).
- [ ] The frame can be collapsed and moved during combat without errors.
