-- Floating Map's dungeon corridors (tests/Travel.lua, tests/Route.lua): the way through a dungeon on
-- DungeonNav's plan. Two things say where you can walk:
--   the floor drawn in the game's own pictures of the rooms (Data/DungeonFloors.lua, made by
--     tools/dungeon_floors.py: a grid per dungeon over its rooms, per floor, and the outdoor ground);
--   where you walked: while DungeonNav's plan is on the card and its locator has a fresh fix, the cells
--     you go through are kept per dungeon and floor (FloatingMapDB.corridors[instance]), joined along
--     your way, and a floor change between two fixes close together is kept as stairs.
-- A route (Find) is an A* search over the grid: a cell you walked costs 1, drawn floor FLOOR, outdoor
-- ground GROUND, anything else WALL (a plan with no drawn floor: a room's box ROOM, anything else
-- UNKNOWN). Floors change on learned stairs, dearer where a room spans both, dearest anywhere between
-- floors no stairs are known between. Its corners are then pulled straight where the line stays on
-- floor. So a route follows the drawn corridors from the first time and what you walked after.
-- Positions are plan pixels (DungeonNav's w2p: world yards to plan pixels), floors DungeonNav's levels.
local _, ns = ...

local C = {}
ns.Corridors = C

C.CELL = 3                   -- yd (a plan with no drawn floor; Data/DungeonFloors.lua has its own)
C.FLOOR, C.GROUND, C.WALL = 1.2, 2, 25            -- a cell's cost: walked 1; drawn floor; ground; else
C.ROOM, C.UNKNOWN = 2.5, 8   -- (a plan with no drawn floor: in a room's box; else)
C.STAIRS, C.ROOM_STAIRS, C.ANY_STAIRS = 2, 20, 80   -- a floor change: learned, in a room on both, anywhere
C.JOIN = 15                  -- yd: two fixes this close are joined (farther: a jump, a lost fix)
C.WEIGHT = 2                 -- A* weighted: a little less short, much quicker (Blackrock Depths end to end: 0.1 s)
C.MAX = 60000                -- nodes looked at, at most (past that, e.g. Dire Maul's wings, joined only outside: the straight line)
local SPAN = 4096            -- (a key: (floor * SPAN + gx) * SPAN + gy)
local NONE = {}              -- (no stairs from a cell: no table made for each one looked at)

local floor, sqrt, abs = math.floor, math.sqrt, math.abs
local function Clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function Has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end

-- plan pixels per yard (DungeonNav's w2p is a turn and a scale)
function C.Scale(map)
    local t = map.w2p
    return sqrt(abs(t[1] * t[5] - t[2] * t[4]))
end
local function Key(f, gx, gy) return (f * SPAN + gx) * SPAN + gy end
local function Unkey(k) return floor(k / (SPAN * SPAN)), floor(k / SPAN) % SPAN, k % SPAN end
C.Key, C.Unkey = Key, Unkey

---------------------------------------------------------------------------
-- The grid of a plan: its drawn floor if Data/DungeonFloors.lua has this plan (the same size), else
-- CELL yards over the whole plan. { size (plan px), ox, oy (its top left), W, H, drawn = { [key] },
-- ground = { [gx, gy key on floor 0] }, has (drawn floor known), sig }; made once per plan
---------------------------------------------------------------------------
local grids = setmetatable({}, { __mode = "k" })
local function Runs(rows, f, out)
    for gy, row in ipairs(rows) do
        local gx, on = 0, false
        for r in row:gmatch("%d+") do
            r = tonumber(r)
            if on then for x = gx, gx + r - 1 do out[Key(f, x, gy - 1)] = true end end
            gx, on = gx + r, not on
        end
    end
end
function C.Grid(map, id)
    local g = grids[map]
    if g then return g end
    local all = ns.DungeonFloors
    local d = type(all) == "table" and all[id]
    if d and d.w == map.w and d.h == map.h then
        g = { size = d.cell, ox = d.ox or 0, oy = d.oy or 0, W = d.W, H = d.H, drawn = {}, ground = {}, has = true }
        for f, rows in pairs(d.floors or {}) do Runs(rows, f, f == 0 and g.ground or g.drawn) end
    else
        local size = C.CELL * C.Scale(map)
        g = { size = size, ox = 0, oy = 0, W = math.ceil(map.w / size), H = math.ceil(map.h / size), drawn = {}, ground = {} }
    end
    g.sig = ("%.4f %.4f %.4f"):format(g.size, g.ox, g.oy)
    grids[map] = g
    return g
end
-- the cell under a plan point
function C.Cell(map, id, x, y)
    local g = C.Grid(map, id)
    return floor((x - g.ox) / g.size), floor((y - g.oy) / g.size), g
end
-- the floor drawn under a plan point: `prefer` if drawn there, else the first that is; nil: none
function C.FloorAt(map, id, x, y, prefer)
    local gx, gy, g = C.Cell(map, id, x, y)
    if prefer and g.drawn[Key(prefer, gx, gy)] then return prefer end
    for f = 1, math.max(1, #(map.levels or {})) do
        if g.drawn[Key(f, gx, gy)] then return f end
    end
    return nil
end

-- the learned ways of a dungeon: { cells = { [key] = true }, stairs = { [key] = { [key] = true } }, grid }
-- (learned on another grid, a regenerated one: started again)
function C.Store(id, db, g)
    db = db or FloatingMapDB
    if type(db) ~= "table" or not id then return nil end
    db.corridors = type(db.corridors) == "table" and db.corridors or {}
    local s = db.corridors[id]
    if type(s) ~= "table" or (g and s.grid and s.grid ~= g.sig) then s = { cells = {}, stairs = {} } db.corridors[id] = s end
    s.cells = type(s.cells) == "table" and s.cells or {}
    s.stairs = type(s.stairs) == "table" and s.stairs or {}
    if g then s.grid = g.sig end
    return s
end

---------------------------------------------------------------------------
-- Learning: a fix (plan px, floor) after the last one: the cells between them kept
---------------------------------------------------------------------------
local last = {}              -- the last fix: { id, x, y, f }
function C.Learn(map, id, x, y, f, db)
    local g = C.Grid(map, id)
    local s = C.Store(id, db, g)
    if not (s and x and y and f) or g.size <= 0 then return end
    local size = g.size
    local gx, gy = floor((x - g.ox) / size), floor((y - g.oy) / size)
    if gx < 0 or gy < 0 or gx >= SPAN or gy >= SPAN then last.id = nil return end
    local k = Key(f, gx, gy)
    s.cells[k] = true
    local p = last
    if p.id == id and p.x then
        local d = sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2) / C.Scale(map)
        if d <= C.JOIN and d > 0 then
            if p.f == f then
                -- (the cells along the way, half a cell apart)
                local steps = math.ceil(sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2) / (size / 2))
                for i = 1, steps - 1 do
                    local t = i / steps
                    s.cells[Key(f, floor((p.x + (x - p.x) * t - g.ox) / size), floor((p.y + (y - p.y) * t - g.oy) / size))] = true
                end
            else
                -- (a floor changed between two fixes close together: stairs, both ways)
                local pk = Key(p.f, floor((p.x - g.ox) / size), floor((p.y - g.oy) / size))
                s.stairs[pk] = s.stairs[pk] or {}
                s.stairs[k] = s.stairs[k] or {}
                s.stairs[pk][k], s.stairs[k][pk] = true, true
            end
        end
    end
    last.id, last.x, last.y, last.f = id, x, y, f
end
function C.Forget() last.id = nil end

---------------------------------------------------------------------------
-- The rooms: the cells inside each room's box (turned with it), per floor, and where a room spans
-- several floors (a place to change floor); made once per plan
---------------------------------------------------------------------------
local rooms = setmetatable({}, { __mode = "k" })
function C.Rooms(map, id)
    local r = rooms[map]
    if r then return r end
    r = { cells = {}, floors = {} }
    local g = C.Grid(map, id)
    local size = g.size
    for _, grp in ipairs(map.groups or {}) do
        local box = grp.box
        if box and grp.levels then
            local hw, hh = box[3] / 2, box[4] / 2
            local cx, cy = box[1] + hw, box[2] + hh
            local a = math.rad(grp.r or 0)
            local co, si = math.cos(a), math.sin(a)
            local reach = sqrt(hw * hw + hh * hh)
            for gx = floor((cx - reach - g.ox) / size), floor((cx + reach - g.ox) / size) do
                for gy = floor((cy - reach - g.oy) / size), floor((cy + reach - g.oy) / size) do
                    local dx, dy = g.ox + (gx + 0.5) * size - cx, g.oy + (gy + 0.5) * size - cy
                    dx, dy = dx * co + dy * si, dy * co - dx * si
                    if gx >= 0 and gy >= 0 and abs(dx) <= hw and abs(dy) <= hh then
                        for _, f in ipairs(grp.levels) do r.cells[Key(f, gx, gy)] = true end
                        if #grp.levels > 1 then r.floors[Key(0, gx, gy)] = grp.levels end
                    end
                end
            end
        end
    end
    rooms[map] = r
    return r
end

---------------------------------------------------------------------------
-- The way: from (plan px, floor) to (plan px, floor) -> { { x, y, f }, ... } (plan px) or nil
---------------------------------------------------------------------------
local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DY = { 0, 0, 1, -1, 1, -1, 1, -1 }
local DIAG = sqrt(2)

local function Heap()
    local costs, ids, size = {}, {}, 0
    local h = {}
    function h.Push(cost, id)
        size = size + 1
        local i = size
        while i > 1 do
            local parent = floor(i / 2)
            if costs[parent] <= cost then break end
            costs[i], ids[i] = costs[parent], ids[parent]
            i = parent
        end
        costs[i], ids[i] = cost, id
    end
    function h.Pop()
        if size == 0 then return end
        local cost, id = costs[1], ids[1]
        local lc, li = costs[size], ids[size]
        costs[size], ids[size] = nil, nil
        size = size - 1
        if size > 0 then
            local i = 1
            while true do
                local child = i * 2
                if child > size then break end
                if child < size and costs[child + 1] < costs[child] then child = child + 1 end
                if costs[child] >= lc then break end
                costs[i], ids[i] = costs[child], ids[child]
                i = child
            end
            costs[i], ids[i] = lc, li
        end
        return cost, id
    end
    return h
end

-- (pause: nil, or called every PAUSE cells looked at; it may yield: Route.lua's search a slice a frame)
local PAUSE = 128
function C.Find(map, id, from, to, db, pause)
    local g = C.Grid(map, id)
    local s = C.Store(id, db, g) or { cells = {}, stairs = {} }
    local r = C.Rooms(map, id)
    local size, W, H = g.size, g.W, g.H
    if not (size and size > 0) then return nil end
    local floors = math.max(1, #(map.levels or {}))
    local drawn, ground, has = g.drawn, g.ground, g.has
    local function Cell(p)
        return Clamp(floor((p.x - g.ox) / size), 0, W - 1), Clamp(floor((p.y - g.oy) / size), 0, H - 1), p.f or 1
    end
    local sx, sy, sf = Cell(from)
    local tx, ty, tf = Cell(to)
    local start, goal = Key(sf, sx, sy), Key(tf, tx, ty)
    local function Cost(k)
        if s.cells[k] then return 1 end
        if has then
            if drawn[k] then return C.FLOOR end
            if ground[k % (SPAN * SPAN)] then return C.GROUND end
            return C.WALL
        end
        if r.cells[k] then return C.ROOM end
        return C.UNKNOWN
    end
    local function Guess(gx, gy, f)
        return sqrt((gx - tx) ^ 2 + (gy - ty) ^ 2) * C.WEIGHT + (f ~= tf and C.STAIRS or 0)
    end
    -- (the floors joined by learned stairs: no stairs made up between those)
    local linked = {}
    for a, list in pairs(s.stairs) do
        local fa = Unkey(a)
        for b in pairs(list) do linked[fa * 64 + Unkey(b)] = true end
    end
    local dist, prev, done = { [start] = 0 }, {}, {}
    local heap = Heap()
    heap.Push(Guess(sx, sy, sf), start)
    local seen, k, d0 = 0, nil, 0
    local function Relax(nk, step, nx, ny, nf)
        local nd = d0 + step
        if not dist[nk] or nd < dist[nk] then
            dist[nk], prev[nk] = nd, k
            heap.Push(nd + Guess(nx, ny, nf), nk)
        end
    end
    while true do
        local _
        _, k = heap.Pop()
        if not k then return nil end
        if k == goal then break end
        if not done[k] then
            done[k] = true
            seen = seen + 1
            if seen > C.MAX then return nil end
            if pause and seen % PAUSE == 0 then pause() end
            local f, gx, gy = Unkey(k)
            d0 = dist[k]
            local here = Cost(k)
            for i = 1, 8 do
                local nx, ny = gx + DX[i], gy + DY[i]
                if nx >= 0 and ny >= 0 and nx < W and ny < H then
                    local nk = Key(f, nx, ny)
                    if not done[nk] then Relax(nk, (here + Cost(nk)) / 2 * (i > 4 and DIAG or 1), nx, ny, f) end
                end
            end
            -- (another floor: its learned stairs; else where a room spans both, dearer; else anywhere, dearest)
            for nk in pairs(s.stairs[k] or NONE) do
                local nf, nx, ny = Unkey(nk)
                if not done[nk] then Relax(nk, C.STAIRS, nx, ny, nf) end
            end
            for nf = 1, floors do
                if nf ~= f then
                    local nk = Key(nf, gx, gy)
                    if not done[nk] then
                        local both = r.floors[Key(0, gx, gy)]
                        if both and Has(both, f) and Has(both, nf) then
                            Relax(nk, C.ROOM_STAIRS, gx, gy, nf)
                        elseif not linked[f * 64 + nf] then
                            Relax(nk, C.ANY_STAIRS, gx, gy, nf)
                        end
                    end
                end
            end
        end
    end
    -- (back from the goal)
    local cells = {}
    k = goal
    while k do
        table.insert(cells, 1, k)
        k = prev[k]
    end
    -- (pulled straight: from each corner, on to the farthest cell the straight line reaches on the same
    -- floor without crossing a dearer cell than the dearest on the way it replaces)
    local function Clear(a, b)
        local fa, ax, ay = Unkey(cells[a])
        local fb, bx, by = Unkey(cells[b])
        if fa ~= fb then return false end
        local worst = 0
        for i = a, b do worst = math.max(worst, Cost(cells[i])) end
        local n = math.max(abs(bx - ax), abs(by - ay)) * 2
        for i = 1, n - 1 do
            local t = i / n
            local cx, cy = floor(ax + (bx - ax) * t + 0.5), floor(ay + (by - ay) * t + 0.5)
            if Cost(Key(fa, cx, cy)) > worst then return false end
        end
        return true
    end
    local keep, i = { 1 }, 1
    while i < #cells do
        local j = i + 1
        while j < #cells and Clear(i, j + 1) do
            j = j + 1
            if pause and j % PAUSE == 0 then pause() end
        end
        keep[#keep + 1] = j
        i = j
    end
    local out = {}
    for n, idx in ipairs(keep) do
        local f, gx, gy = Unkey(cells[idx])
        out[n] = { g.ox + (gx + 0.5) * size, g.oy + (gy + 0.5) * size, f }
    end
    -- (the ends exactly where asked)
    out[1] = { from.x, from.y, sf }
    if #out == 1 then out[2] = { to.x, to.y, tf } else out[#out] = { to.x, to.y, tf } end
    return out, seen
end
