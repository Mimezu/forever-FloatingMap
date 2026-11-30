# Floating Map

A floating map card of its own: the zone you're in, in a rounded frame with a soft shadow.

- The zone's art and the parts you've explored, your quests' areas, your quests (Blizzard's
  badges), you (Blizzard's arrow) and your party (class-coloured dots).
- What Blizzard's map shows, with its icons: flight masters, dungeon entrances, points of
  interest, portals, quests to pick up, rares, your map pin, your corpse.
- Hover a mark: its name.
- It follows you from zone to zone, centred on you.
- The zone's name above it, in the flight line's style (Gamepad Companion).
- Hover it: two thin gold lines under it.
  - **Opacity**
  - **Moving**: how much stays while you move
- Hover it: **OpenMap** or **Blizzard** at the top right picks the map. Click to switch.
- Drag the zone's name to move it, its lower right corner to size it (gold beads there on hover).
- Drag inside the map to pan it; it eases back to you a few seconds after. Wheel: zoom.
- Pad: its cursor, as the mouse (point at a line, A).

Blizzard's world map (M, L) is never touched. The card is a window of its own, drawn from the
game's map data.

## With OpenMap

While its world map is closed, OpenMap lends its seamless map to the card (and you can pan past
the zone's edges), with its own quest icons, party dots and arrow, kept up on the card. Opening M
takes it back at once; the card shows the zone's own art meanwhile. **Blizzard** on the card: always
the zone's (or dungeon's) own art.
This needs a small change in OpenMap (`API.lua`, `Map/Stitch.lua`, `Map/PadView.lua`, `Map/Quests.lua`,
`Map/Nav.lua`, marked "local change"); an
OpenMap update removes it, and the card then shows the zone's own art.

OpenMap builds its map a few seconds after each loading screen (in gamepad mode: with its controller
view on). Until then the card shows the zone's own art. With OpenMap's map the wheel zooms out to
the whole world and further in. `/fmap why` says
why OpenMap's map isn't on the card.

## Open it

- Gamepad Companion: Choose > Windows > Floating map
- Key binding: Floating map (Key Bindings > AddOns)
- `/fmap` opens or closes it. `/fmap reset`: size, place, opacity, zoom.

## Tests

`lua5.1 tests/Pure.lua`, `lua5.1 tests/Smoke.lua` and `lua5.1 tests/OpenMapLend.lua` from this folder.
