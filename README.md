# Floating Map

The M map as a clean floating card: just the map, in a rounded frame with a soft shadow.

- No border, title bar, buttons or quest list. Quest areas, pins and everything OpenMap draws stay.
- The zone's name above it, in the flight line's style (Gamepad Companion).
- Hover it (or give it pad focus): two thin gold lines under it.
  - **Opacity**
  - **Moving**: how much stays while you move
- Drag the name to move it. Drag any edge or corner to size it.

L still opens Blizzard's map with the quest log. Full screen and battlegrounds keep Blizzard's map.

## Commands

| | |
|---|---|
| `/fmap` | on / off |
| `/fmap reset` | size, place, opacity |

Key binding: Floating map (Key Bindings > AddOns).

## Limits

- Not placed, sized or switched in combat (the map holds a protected pin). Done when the fight ends.
- OpenMap needs its small local change (`Map/Window.lua`, `Map/Nav.lua`, marked "local change"), or the two fight over the window. An OpenMap update removes it.

## Tests

`lua5.1 tests/Pure.lua` and `lua5.1 tests/Smoke.lua` from this folder.
