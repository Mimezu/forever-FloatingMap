-- lua5.1 tests/Pure.lua (from the addon's folder)
local ns = {}
assert(loadfile("Pure.lua"))("FloatingMap", ns)
local P = ns.P
local n = 0
local function eq(a, b, what)
    n = n + 1
    if type(a) == "number" and type(b) == "number" then
        assert(math.abs(a - b) < 1e-6, ("%s: %s ~= %s"):format(what, a, b))
    else
        assert(a == b, ("%s: %s ~= %s"):format(what, tostring(a), tostring(b)))
    end
end

-- Fill: defaults, and nonsense put right
local db = P.Fill(nil)
eq(db.shown, false, "closed by default"); eq(db.zoom, 1, "zoom")
eq(db.w, 520, "w"); eq(db.h, 340, "h"); eq(db.place, false, "no place")
eq(db.opacity, 1, "opacity"); eq(db.moving, 0.6, "moving")
db = P.Fill({ w = 10, h = 1e9, opacity = 0, moving = 5, place = { "CENTER", "CENTER", 0 / 0, 4 } })
eq(db.w, P.MIN_W, "w clamped up"); eq(db.h, 3000, "h clamped down")
eq(db.opacity, 0.2, "opacity floor"); eq(db.moving, 1, "moving ceiling")
eq(db.place, false, "NaN place dropped")
db = P.Fill({ shown = true, on = true, place = { "TOPLEFT", "BOTTOMLEFT", 12, 300 } })
eq(db.shown, true, "shown kept"); eq(db.on, nil, "old switch dropped"); eq(db.place[3], 12, "place kept")
eq(P.Fill({ opacity = "x" }).opacity, 0.2, "junk opacity")
-- the sources: the outdoor choice Blizzard or OpenMap, the dungeon choice any; junk put right
eq(db.source, "openmap", "OpenMap outdoors by default"); eq(db.sourceIn, "blizzard", "Blizzard inside by default")
eq(P.Fill({ source = "dungeonmap" }).source, "openmap", "a dungeon source outdoors: dropped")
eq(P.Fill({ sourceIn = "dungeonnav" }).sourceIn, "dungeonnav", "a dungeon choice kept")
eq(P.Fill({ sourceIn = "nope" }).sourceIn, "blizzard", "junk dungeon choice dropped")

-- the source wanted: the choice for here if its addon can draw here, else the outdoor one, else Blizzard
local can = { blizzard = true, openmap = true, dungeonmap = false, dungeonnav = true }
local function avail(k) return can[k] end
local s = { source = "openmap", sourceIn = "dungeonmap" }
eq(P.Source(s, false, avail), "openmap", "outdoors: the outdoor choice")
eq(P.Source(s, true, avail), "openmap", "inside, its addon can't draw here: the outdoor choice")
can.dungeonmap = true
eq(P.Source(s, true, avail), "dungeonmap", "inside, it can: the dungeon choice")
eq(s.sourceIn, "dungeonmap", "the choice itself kept")
can.openmap, can.dungeonmap = false, false
eq(P.Source(s, true, avail), "blizzard", "nothing can: Blizzard")
eq(P.Source(s, false, avail), "blizzard", "outdoors without OpenMap: Blizzard")
-- the circles: none without an addon; Blizzard first, then the addons in order
can.openmap, can.dungeonnav = false, false
eq(#P.Shown(avail), 0, "no addon usable: no circles")
can.openmap, can.dungeonnav = true, true
eq(table.concat(P.Shown(avail), " "), "blizzard openmap dungeonnav", "Blizzard, then the addons that can")
-- the next circle round the row
local keys = P.Shown(avail)
eq(P.Next(keys, "blizzard", 1), "openmap", "next"); eq(P.Next(keys, "dungeonnav", 1), "blizzard", "round")
eq(P.Next(keys, "blizzard", -1), "dungeonnav", "back round"); eq(P.Next(keys, "dungeonmap", 1), "blizzard", "not in the row: the first")
eq(P.Next({}, "blizzard", 1), nil, "no circles: nothing")
-- a dungeon Blizzard and OpenMap have no map of (Razorfen Downs): the first that can draw, its circles only
can.blizzard, can.openmap, can.dungeonmap, can.dungeonnav = false, false, false, true
eq(P.Source({ source = "openmap", sourceIn = "blizzard" }, true, avail), "dungeonnav", "no Blizzard map here: DungeonNav's")
eq(#P.Shown(avail), 0, "one map only: no circles")
can.dungeonmap = true
eq(table.concat(P.Shown(avail), " "), "dungeonmap dungeonnav", "no Blizzard circle without its map")
eq(P.Source({ source = "openmap", sourceIn = "blizzard" }, true, avail), "dungeonmap", "the first that can, in order")

-- the alpha wanted
eq(P.Target(0.8, 0.5, false, false), 0.8, "still")
eq(P.Target(0.8, 0.5, true, false), 0.4, "moving")
eq(P.Target(0.8, 0.5, true, true), 0.8, "moving, mouse on it")

-- easing
eq(P.Step(0, 1, 0.1, 5), 0.5, "half way")
eq(P.Step(0, 1, 1, 5), 1, "no overshoot")
eq(P.Step(0.3, 0.3, 0.016, 5), 0.3, "there")

-- the lines
eq(P.ValueAt(75, 150, 0.2, 1), 0.6, "middle")
eq(P.ValueAt(-20, 150, 0.2, 1), 0.2, "left of it")
eq(P.ValueAt(999, 150, 0.2, 1), 1, "right of it")
eq(P.Frac(0.6, 0.2, 1), 0.5, "frac")
eq(P.Frac(5, 0.2, 1), 1, "frac clamped")
eq(P.Percent(0.6), "60%", "percent")
eq(P.Percent(0.125), "13%", "percent rounds")

-- the card round the box, and back
local cw, ch = P.CardSize(760, 500)
eq(cw, 760 + 2 * P.PAD, "card w"); eq(ch, 500 + P.TOP + P.BARS + P.PAD, "card h")
local w, h = P.BoxSize(cw, ch)
eq(w, 760, "box w"); eq(h, 500, "box h")

-- the view: fills the box, centred on the player, never past the art's edges
local s, l, t = P.View(500, 300, 1000, 600, 1, 0.5, 0.5)
eq(s, 0.5, "fit scale"); eq(l, 0, "fit left"); eq(t, 0, "fit top")
s, l, t = P.View(500, 300, 1000, 600, 2, 0.5, 0.5)
eq(s, 1, "zoom 2"); eq(l, -250, "centred x"); eq(t, -150, "centred y")
s, l, t = P.View(500, 300, 1000, 600, 2, 0, 0)
eq(l, 0, "top-left corner clamps x"); eq(t, 0, "top-left corner clamps y")
s, l, t = P.View(500, 300, 1000, 600, 2, 1, 1)
eq(l, -500, "far corner clamps x"); eq(t, -300, "far corner clamps y")
s = P.View(500, 500, 1000, 600, 1)
eq(s, 500 / 600, "a tall box: fills the height")
eq(P.View(500, 300, 1000, 600, 99), 2.0, "zoom capped at 4")
-- explored overlay tiles
local px, f = P.Tile(1, 2, 300, 256)
eq(px, 256, "full tile"); eq(f, 1, "full file")
px, f = P.Tile(2, 2, 300, 256)
eq(px, 44, "partial tile"); eq(f, 44 / 64, "partial file share")
px, f = P.Tile(2, 2, 512, 256)
eq(px, 256, "exact: last tile full"); eq(f, 1, "exact: full file")

-- saved places: a bad anchor name or offset dropped, numbers as text read
eq(P.Fill({ place = { "CENTRE", "CENTER", 0, 0 } }).place, false, "bad anchor dropped")
eq(P.Fill({ place = { "CENTER", "CENTER", 1e9, 0 } }).place, false, "far offset dropped")
eq(P.Fill({ place = { "TOP", "TOP", "12", "-30" } }).place[4], -30, "text offset read")
-- the edges of the sums
local px1, f1 = P.Tile(1, 1, 100, 256)
eq(px1, 100, "a single partial tile"); eq(f1, 100 / 128, "its file share")
local s0, l0, t0 = P.View(400, 200, 1000, 600, 1)
eq(l0, 0, "no player: the zone's middle, clamped x"); eq(t0, -(600 * s0 - 200) / 2, "no player: centred y")
eq(P.Step(0.3, 1, nil), 0.3, "no time: no step")

-- past the zone's edges with OpenMap's map round it
local fs, fl, ft = P.View(500, 300, 1000, 600, 2, 0, 0, true)
eq(fl, 250, "free: the zone's corner at the centre x"); eq(ft, 150, "free: y")
local zx, zy = P.Centre(500, 300, 1000, 600, fs, fl, ft)
eq(zx, 0, "the centre back x"); eq(zy, 0, "the centre back y")
local px2, py2 = P.Pan(0.5, 0.5, 100, -50, 1000, 600, 1)
eq(px2, 0.4, "a drag right moves the centre left"); eq(py2, 0.5 + 50 / 600, "a drag up moves it down")
local u, v, k = P.WorldView({ 0.2, 0.3, 0.4, 0.5 }, 0.5, 0.5, 1000, 0.5, 10000)
eq(u, 0.3, "world u"); eq(v, 0.4, "world v"); eq(k, 0.5 * 1000 / (0.2 * 10000), "view px per world unit")

-- zooming out with OpenMap's map: down to the whole world in the box
local wz = P.WorldZoom(500, 300, 1000, 600, { 0.2, 0.3, 0.4, 0.5 })
eq(wz, 0.2, "the world fits at a fifth (the zone a fifth of the world)")
eq(P.View(500, 300, 1000, 600, 0.2, 0.5, 0.5, true), 0.1, "free: zoomed out below 1")
eq(P.View(500, 300, 1000, 600, 0.2, 0.5, 0.5), 0.5, "the zone's own art: never below filling the box")
eq(P.View(500, 300, 1000, 600, 12, 0.5, 0.5, true), 6, "free: in further than 4")

-- pasted coordinates: x, y, the words before, the words after
local function C(t) return table.concat({ tostring(select(1, P.Coords(t))), tostring(select(2, P.Coords(t))),
    tostring(select(3, P.Coords(t))), tostring(select(4, P.Coords(t))) }, "|") end
eq(C("73, 63"), "73|63|nil|nil", "a comma and a space")
eq(C("73 63"), "73|63|nil|nil", "a space")
eq(C("73.0,63.5"), "73|63.5|nil|nil", "decimals, a comma")
eq(C("  73,63\n"),"73|63|nil|nil", "a comma alone, a line end")
eq(C("/way 73 63"), "73|63|nil|nil", "/way")
eq(C("/way Feralas 73.2 63.9 Writhing Deep"), "73.2|63.9|Feralas|Writhing Deep", "/way with a zone and a name")
eq(C("/way #1444 73 63"), "73|63|nil|nil", "/way with a map id")
eq(C("Writhing Deep entrance 73, 63"), "73|63|Writhing Deep entrance|nil", "words first: kept")
eq(C("73,5 63,2"), "73.5|63.2|nil|nil", "decimal commas")
eq(C("B2 73 63"), "73|63|B2|nil", "a number in a word: no coordinate")
eq(C("Room 120 73 63"), "73|63|Room 120|nil", "past 100: not a pair")
eq(P.Coords("Feralas"), nil, "no numbers: nil")
eq(P.Coords("73"), nil, "one number: nil")
eq(P.Coords("73 / 63"), nil, "not side by side: nil")
eq(P.Coords(nil), nil, "nothing: nil")

print(("FloatingMap pure: %d checks ok"):format(n))
