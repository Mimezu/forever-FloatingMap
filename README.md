# Floating Map

The M map as a clean floating card: just the map, in a rounded frame with a soft shadow.

- No border, title bar, buttons or quest list. Quest areas, pins and what OpenMap draws stay.
- Other addons' buttons over the map stay off the card (OpenMap's tabs, favourites,
  coordinates and menus; Mastercraft's Nodes button).
- The zone's name above it, in the flight line's style (Gamepad Companion).
- Hover it, or give it pad focus: two thin gold lines under it.
  - **Opacity**
  - **Moving**: how much stays while you move
- Mouse: drag the name to move it, any edge or corner to size it, a line or its wheel to set it.
- Pad: D-pad up picks a line, L1 / R1 move it.

L opens Blizzard's map with the quest log, unchanged: everything is put back as the card
leaves and each time the map closes. Forever Windows and OpenMap keep laying it out.
Full screen and battlegrounds keep Blizzard's map too.

## Commands

| | |
|---|---|
| `/fmap` | on / off |
| `/fmap reset` | size, place, opacity |

Key binding: Floating map (Key Bindings > AddOns).

## Limits

- Not placed, sized or switched in combat (the map holds a protected pin). Done when the fight ends.
- OpenMap needs its local change (lines marked "local change" in `Map/`), or it fights over the
  window and its buttons stay on the card. An OpenMap update removes it.

## Tests

`lua5.1 tests/Pure.lua` and `lua5.1 tests/Smoke.lua` from this folder.
