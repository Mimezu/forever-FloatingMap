# Floating Map

A floating map card of its own: the zone you're in, in a rounded frame with a soft shadow.

- The zone's art and the parts you've explored, your quests' areas, a gold bead for each quest
  still to do, a gold `?` where one is done, you (an arrow) and your party (dots).
- What Blizzard's map shows, with its icons: flight masters, dungeon entrances, points of
  interest, portals, quests to pick up, rares, your map pin, your corpse.
- Hover a mark: its name.
- It follows you from zone to zone, centred on you.
- The zone's name above it, in the flight line's style (Gamepad Companion).
- Hover it: two thin gold lines under it.
  - **Opacity**
  - **Moving**: how much stays while you move
- Drag it anywhere to move it, any edge or corner to size it. Wheel: zoom.
- Pad: its cursor, as the mouse (point at a line, A).

Blizzard's world map (M, L) is never touched. The card is a window of its own, drawn from the
game's map data.

## Open it

- Gamepad Companion: Choose > Windows > Floating map
- Key binding: Floating map (Key Bindings > AddOns)
- `/fmap` opens or closes it. `/fmap reset`: size, place, opacity, zoom.

## Tests

`lua5.1 tests/Pure.lua` and `lua5.1 tests/Smoke.lua` from this folder.
