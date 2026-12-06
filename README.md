# Floating Map

A map card of its own: your zone, quests, party and route, in a rounded frame. Blizzard's map
(M) is never touched.

## Use

| | |
|---|---|
| Open, close | `/fmap`, its key binding, or Gamepad Companion: Choose > Windows > Floating map |
| Move, size | drag the zone's name; the gold beads at the lower right |
| Pan, zoom | drag inside the map; the wheel |
| Opacity, Moving | the two gold lines under it, on hover |
| Map source | the small circles at the top left (Blizzard, OpenMap, DungeonMap, DungeonNav) |
| Next floor | click the gold circle again, in a dungeon |
| Route | right-click a spot or mark; again on the destination clears it; Ctrl+V pastes coordinates |
| Pad | Focus UI with the card open, the binding **Floating map: pad**, or `/fmap pad` |
| Reset | `/fmap reset` (size, place, opacity, zoom); `/fmap why` says why a source is missing |

Pad on the card: left stick the reticle, right stick zoom, R3 route, d-pad and A the circles and
lines, L1 / R1 the map, L2 / R2 zoom, B gives the pad back.

Settings: `FloatingMapDB` (account), `FloatingMapCharDB` (route, flight paths per character).

## More

- [docs/GUIDE.md](docs/GUIDE.md): every source, the route engine, the pad, credits.
- Route engine adapted from OpenMap On Gamepad (nolwe) and Shortest Path Forever (cjber):
  GPL-3.0-or-later (`LICENSE`). Flight and dungeon art data from OpenMap (MIT).

## Tests

`lua5.1 tests/<Pure|Smoke|Sources|OpenMapLend|Route|Travel>.lua` from this folder.

## Changes

### 0.15.2 (2026-12-06)
- Routes use only flights this character has: a flight map open unmarks the ones not learned.
- A save from another character drops its flights and route.

### 0.15.1 (2026-12-04)
- No more blinking tooltips in dungeons with DungeonNav's map on the card.

### 0.15.0 (2026-12-03)
- OpenMap's map on the card with any OpenMap: no change to OpenMap needed.

### 0.14.1 (2026-12-03)
- No more stutters while a route is worked out.
- Dungeon routes no longer freeze the game when no way is found.
- Your route survives a /reload inside a dungeon.
- The pad's sticks work when the card first opened in a fight.
- The right stick zooms DungeonMap's minimap on the card.
