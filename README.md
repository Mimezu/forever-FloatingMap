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
- Drag the zone's name to move it, its lower right corner to size it (gold beads there on hover).
- Drag inside the map to pan it; it eases back to you a few seconds after. Wheel: zoom.

Blizzard's world map (M, L) is never touched. The card is a window of its own, drawn from the
game's map data.

## Where the map comes from

With a map addon installed, small circles at the map's top left pick it; the gold ring marks the one
shown. Hover a circle: its name. One choice is kept for outdoors, one for dungeons. In a dungeon
the title is the dungeon's name; click the gold circle again for the next floor.

- **Blizzard**: the zone's own art; in a dungeon, Blizzard's dungeon map, floor by floor (art
  from OpenMap's MIT data, `DungeonArt.lua`).
- **OpenMap**: its seamless map, lent to the card while its world map is closed, with its own
  icons, party dots and arrow; pan past the zone's edges, zoom out to the world. Needs a small
  local change in OpenMap (`API.lua`, `Map/*.lua`, marked "local change"); `/fmap why` says why
  it isn't on the card. In a dungeon: OpenMap's dungeon map (drawn ones for Forever's own).
- **DungeonMap** (in a dungeon): the live minimap, big, in the card. Wheel: its zoom. The M map
  takes it back while open.
- **DungeonNav** (in a dungeon it has a plan of): the plan, its bosses, you on it found by its locator.

## Pad

Opening the card never takes the pad. **Focus UI** with the card open (and no game window to
focus) puts the pad on it; again gives it back. Also the binding **Floating map: pad** or
`/fmap pad`. D-pad: circles and lines. A: pick. B: give the pad back. L1 / R1: the map
(also **Floating map: next map**, `/fmap next`). L2 / R2: zoom. Sticks: never taken.

## Open it

- Gamepad Companion: Choose > Windows > Floating map
- Key binding: Floating map (Key Bindings > AddOns)
- `/fmap` opens or closes it. `/fmap reset`: size, place, opacity, zoom.

## Tests

`lua5.1 tests/Pure.lua`, `tests/Smoke.lua`, `tests/Sources.lua`, `tests/OpenMapLend.lua` from this folder.
