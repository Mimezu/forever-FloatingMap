-- FloatingMap's sums, no game calls (tests/Pure.lua)
local _, ns = ...
local P = {}
ns.P = P

P.DEFAULTS = { shown = false, w = 520, h = 340, place = false, opacity = 1, moving = 0.6, zoom = 1 }
P.MIN_W, P.MIN_H = 320, 200          -- the map's own box, smallest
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

-- The saved table, every field there and sane
function P.Fill(db)
    if type(db) ~= "table" then db = {} end
    for k, v in pairs(P.DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.shown = db.shown and true or false
    db.on = nil
    db.w = math.floor(P.Clamp(db.w, P.MIN_W, 4000) + 0.5)
    db.h = math.floor(P.Clamp(db.h, P.MIN_H, 3000) + 0.5)
    db.opacity = P.Clamp(db.opacity, P.OPACITY[1], P.OPACITY[2])
    db.moving = P.Clamp(db.moving, P.MOVING[1], P.MOVING[2])
    db.zoom = P.Clamp(db.zoom, 1, 4)
    local p = db.place
    if type(p) ~= "table" or type(p[1]) ~= "string" or type(p[2]) ~= "string"
        or not tonumber(p[3]) or not tonumber(p[4]) or p[3] ~= p[3] or p[4] ~= p[4] then
        db.place = false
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
-- the player (px, py: 0..1; nil: the zone's middle) as far as the art's edges allow.
-- -> scale, left, top (the art's top left in the box, top downward positive)
P.ZOOM = { 1, 4 }
function P.View(vw, vh, W, H, zoom, px, py)
    if not (W and H and W > 0 and H > 0 and vw > 0 and vh > 0) then return 1, 0, 0 end
    local s = math.max(vw / W, vh / H) * P.Clamp(zoom or 1, P.ZOOM[1], P.ZOOM[2])
    local cx, cy = (px or 0.5) * W * s, (py or 0.5) * H * s
    local left = P.Clamp(vw / 2 - cx, vw - W * s, 0)
    local top = P.Clamp(vh / 2 - cy, vh - H * s, 0)
    return s, left, top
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
