-- FloatingMap's sums, no game calls (tests/Pure.lua)
local _, ns = ...
local P = {}
ns.P = P

P.DEFAULTS = { shown = false, w = 520, h = 340, place = false, opacity = 1, moving = 0.6, zoom = 1,
    source = "openmap", sourceIn = "blizzard" }
P.MIN_W, P.MIN_H = 320, 200          -- the map's own box, smallest
-- where the map comes from: the circles' order. Outdoors: Blizzard's own art or OpenMap's map
-- (db.source); in a dungeon or raid, DungeonMap's minimap and DungeonNav's plan too (db.sourceIn)
P.SOURCES = { "blizzard", "openmap", "dungeonmap", "dungeonnav" }
P.OUTDOORS = { blizzard = true, openmap = true }
P.OPACITY = { 0.2, 1 }               -- the opacity line's ends
P.MOVING = { 0.1, 1 }                -- the moving line's ends: a share of the opacity (never 0: an
                                     --  unseen map still takes the clicks)

function P.Clamp(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- a frame's anchor points
P.POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }

function P.Has(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

-- The source wanted now: the choice for here (inside: db.sourceIn; else db.source) if its addon can
-- draw here (avail(key)), else the outdoor choice, else Blizzard's own art. The choice itself is kept.
function P.Source(db, inside, avail)
    local want = inside and db.sourceIn or db.source
    if avail(want) then return want end
    if inside and avail(db.source) then return db.source end
    for _, key in ipairs(P.SOURCES) do
        if avail(key) then return key end
    end
    return "blizzard"
end

-- The circles to show: each map that can draw here (Blizzard's too: a dungeon may have none), in
-- P.SOURCES' order; none at all with one or none to pick from
function P.Shown(avail)
    local keys = {}
    for _, key in ipairs(P.SOURCES) do
        if avail(key) then keys[#keys + 1] = key end
    end
    if #keys < 2 then return {} end
    return keys
end

-- The next circle from the current one, round the row (dir 1 / -1); nil with none to step to
function P.Next(keys, current, dir)
    if #keys < 2 then return nil end
    for i, key in ipairs(keys) do
        if key == current then return keys[(i - 1 + (dir or 1)) % #keys + 1] end
    end
    return keys[1]
end

-- The saved table, every field there and sane
function P.Fill(db)
    if type(db) ~= "table" then db = {} end
    for k, v in pairs(P.DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.shown = db.shown and true or false
    db.on = nil
    if not P.OUTDOORS[db.source] then db.source = "openmap" end
    if not P.Has(P.SOURCES, db.sourceIn) then db.sourceIn = "blizzard" end
    db.w = math.floor(P.Clamp(db.w, P.MIN_W, 4000) + 0.5)
    db.h = math.floor(P.Clamp(db.h, P.MIN_H, 3000) + 0.5)
    db.opacity = P.Clamp(db.opacity, P.OPACITY[1], P.OPACITY[2])
    db.moving = P.Clamp(db.moving, P.MOVING[1], P.MOVING[2])
    db.zoom = P.Clamp(db.zoom, P.ZOOM_FREE[1], P.ZOOM_FREE[2])
    local p = db.place
    local x, y = type(p) == "table" and tonumber(p[3]), type(p) == "table" and tonumber(p[4])
    if type(p) ~= "table" or not P.POINTS[p[1]] or not P.POINTS[p[2]]
        or not x or not y or x ~= x or y ~= y or math.abs(x) > 10000 or math.abs(y) > 10000 then
        db.place = false
    else
        p[3], p[4] = x, y
    end
    return db
end

-- The map's alpha wanted: its opacity, times the moving share while you move (not while the
-- mouse is on it, as Blizzard's own fade)
function P.Target(opacity, moving, isMoving, held)
    if isMoving and not held then return opacity * moving end
    return opacity
end

-- cur toward target, rate per second (no overshoot)
function P.Step(cur, target, dt, rate)
    local k = math.min(1, math.max(0, (dt or 0) * (rate or 6)))
    return cur + (target - cur) * k
end

-- A line's value from where on it (0..width) the cursor is
function P.ValueAt(x, width, lo, hi)
    local f = width > 0 and P.Clamp(x / width, 0, 1) or 0
    return lo + (hi - lo) * f
end

-- ... and where on it a value sits (0..1)
function P.Frac(v, lo, hi)
    if hi <= lo then return 0 end
    return P.Clamp((v - lo) / (hi - lo), 0, 1)
end

function P.Percent(v) return ("%d%%"):format(math.floor((tonumber(v) or 0) * 100 + 0.5)) end

-- The card round the map's box: the name's band above, the lines' band below, room for the
-- shadow at the sides. -> card width, height
P.PAD, P.TOP, P.BARS = 18, 34, 42
function P.CardSize(w, h) return w + 2 * P.PAD, h + P.TOP + P.BARS + P.PAD end
function P.BoxSize(cw, ch) return cw - 2 * P.PAD, ch - P.TOP - P.BARS - P.PAD end

-- The view: the zone's art (W x H) filling the box (vw x vh, no empty edges), zoomed, centred on
-- (cx, cy: 0..1 on the zone; nil: its middle) as far as the art's edges allow; `free`: past its
-- edges too (OpenMap's map round it, seamless).
-- -> scale, left, top (the art's top left in the box, top downward positive)
P.ZOOM = { 1, 4 }                   -- the zone's own art: from filling the box to 4 times that
P.ZOOM_FREE = { 0.002, 16 }         -- OpenMap's map round it: out to the world, in to the streets
function P.View(vw, vh, W, H, zoom, cx, cy, free)
    if not (W and H and W > 0 and H > 0 and vw > 0 and vh > 0) then return 1, 0, 0 end
    local range = free and P.ZOOM_FREE or P.ZOOM
    local s = math.max(vw / W, vh / H) * P.Clamp(zoom or 1, range[1], range[2])
    local left, top = vw / 2 - (cx or 0.5) * W * s, vh / 2 - (cy or 0.5) * H * s
    if not free then
        left = P.Clamp(left, vw - W * s, 0)
        top = P.Clamp(top, vh - H * s, 0)
    end
    return s, left, top
end

-- the zone point at the box's centre, for a view (scale, left, top)
function P.Centre(vw, vh, W, H, s, left, top)
    return (vw / 2 - left) / (W * s), (vh / 2 - top) / (H * s)
end

-- a drag on the map: the centre moved against the cursor (dx, dy: view px since the press)
function P.Pan(cx0, cy0, dx, dy, W, H, s)
    return cx0 - dx / (W * s), cy0 - dy / (H * s)
end

-- the least zoom with OpenMap's map: the whole world in the box (the zone's art W x H filling the
-- box at zoom 1; rect: the zone on the world, 0..1)
function P.WorldZoom(vw, vh, W, H, rect)
    local base = math.max(vw / W, vh / H)
    if not (rect and base > 0) then return P.ZOOM[1] end
    local z = math.max(vw * (rect[3] - rect[1]) / (W * base), vh * (rect[4] - rect[2]) / (H * base))
    return P.Clamp(z, P.ZOOM_FREE[1], 1)
end

-- OpenMap's view for ours: the world point at the box's centre and view px per world unit, from the
-- zone's rectangle on OpenMap's world (u0, v0, u1, v1) and its world size (WW)
function P.WorldView(rect, zx, zy, W, s, WW)
    local u = rect[1] + zx * (rect[3] - rect[1])
    local v = rect[2] + zy * (rect[4] - rect[2])
    return u, v, s * W / ((rect[3] - rect[1]) * WW)
end

-- An explored overlay's tile: its size in art pixels and the share of its file used
-- (the last row and column are partial; their files are the next power of two up)
function P.Tile(k, count, total, tile)
    if k < count then return tile, 1 end
    local px = total % tile
    if px == 0 then px = tile end
    local file = 16
    while file < px do file = file * 2 end
    return px, px / file
end

---------------------------------------------------------------------------
-- Routes (Route.lua: the card's route to here)
---------------------------------------------------------------------------
-- A map in the world, from where three of its points are (its top left o, top right r, bottom left
-- d: { x, y } world yards): any axes, any turn. nil: no map there.
function P.Affine(o, r, d)
    if not (o and r and d) then return nil end
    local a, b, c, e = r[1] - o[1], d[1] - o[1], r[2] - o[2], d[2] - o[2]
    local det = a * e - b * c
    if det == 0 or det ~= det then return nil end
    return { o[1], o[2], a, b, c, e, det }
end
function P.ToWorld(f, u, v) return f[1] + f[3] * u + f[4] * v, f[2] + f[5] * u + f[6] * v end
function P.ToMap(f, x, y)
    local dx, dy = x - f[1], y - f[2]
    return (f[6] * dx - f[4] * dy) / f[7], (f[3] * dy - f[5] * dx) / f[7]
end

-- a line's points ({ x, y }) kept at least `gap` apart, its ends always kept
function P.Thin(pts, gap)
    local out, n = {}, #pts
    if n == 0 then return out end
    out[1] = pts[1]
    local g2 = gap * gap
    for i = 2, n - 1 do
        local l, p = out[#out], pts[i]
        local dx, dy = p[1] - l[1], p[2] - l[2]
        if dx * dx + dy * dy >= g2 then out[#out + 1] = p end
    end
    if n > 1 then out[#out + 1] = pts[n] end
    return out
end

-- The pad's reticle, as Blizzard's gamepad map moves its own (SoftCursor, MapCanvas_ScrollContainer):
-- the left stick at a speed inside the map, the map sliding when it presses on an edge, the right
-- stick zooming round it.
P.DEAD = 0.15                        -- a stick's rest
function P.Stick(x, y)
    if not (x and y) or x * x + y * y < P.DEAD * P.DEAD then return 0, 0 end
    return x, y
end
-- the reticle moved (view px, y down; sx, sy the stick, y up) and kept `edge` inside the view;
-- the slide the map takes (view px) where it presses on an edge
function P.Reticle(x, y, sx, sy, speed, dt, w, h, edge)
    local nx, ny = x + sx * speed * dt, y - sy * speed * dt
    local cx = P.Clamp(nx, edge, math.max(edge, w - edge))
    local cy = P.Clamp(ny, edge, math.max(edge, h - edge))
    local px = (nx ~= cx) and sx * speed * dt or 0
    local py = (ny ~= cy) and -sy * speed * dt or 0
    return cx, cy, px, py
end
-- a zoom round a point of the view (rx, ry): the new centre (0..1 on the art) keeping the art point
-- under it where it is
function P.ZoomAround(vw, vh, W, H, s0, l0, t0, s1, rx, ry)
    local u, v = (rx - l0) / (W * s0), (ry - t0) / (H * s0)
    return P.Centre(vw, vh, W, H, s1, rx - u * W * s1, ry - v * H * s1)
end

-- a time left: "3:20", "1 h 05"; a distance: "42 yd"
function P.Clock(secs)
    secs = math.max(0, math.floor((tonumber(secs) or 0) + 0.5))
    if secs >= 3600 then return ("%d h %02d"):format(math.floor(secs / 3600), math.floor(secs % 3600 / 60)) end
    return ("%d:%02d"):format(math.floor(secs / 60), secs % 60)
end
function P.Yards(d) return ("%d yd"):format(math.floor((tonumber(d) or 0) + 0.5)) end

-- Pasted coordinates: "73, 63", "73 63", "73.0,63.5", "73,5 63,2", "/way Feralas 73 63 Writhing Deep",
-- "Writhing Deep 73, 63". x, y (0..100), then the words before them (a zone, or a name) and after
-- them (a name), nil when none; nil when there are no coordinates. The first two numbers next to
-- each other (a space, a comma between) in 0..100; a number in a word ("B2") is no coordinate.
local function Words(s)
    s = s:gsub("^[%s,;:%-]+", ""):gsub("[%s,;:%-]+$", "")
    return s ~= "" and s or nil
end
function P.Coords(text)
    if type(text) ~= "string" then return nil end
    local s = text:gsub("[\r\n]+", " ")
    s = s:gsub("^%s*/%a+%s*", "", 1):gsub("^#%d+%s*", "", 1)          -- (/way, then a map id: #1444)
    if s:find("%d,%d+%s+%d+,%d") then s = s:gsub("(%d),(%d)", "%1.%2") end   -- (decimal commas)
    local nums, at = {}, 1
    while true do
        local a, b = s:find("%d+%.?%d*", at)
        if not a then break end
        local before, after = s:sub(a - 1, a - 1), s:sub(b + 1, b + 1)
        if not (before:find("[%a_]") or after:find("[%a_]")) then
            nums[#nums + 1] = { a = a, b = b, v = tonumber(s:sub(a, b)) }
        end
        at = b + 1
    end
    for i = 1, #nums - 1 do
        local p, q = nums[i], nums[i + 1]
        if s:sub(p.b + 1, q.a - 1):find("^[%s,;]+$") and p.v and q.v
            and p.v >= 0 and p.v <= 100 and q.v >= 0 and q.v <= 100 then
            return p.v, q.v, Words(s:sub(1, p.a - 1)), Words(s:sub(q.b + 1))
        end
    end
    return nil
end
