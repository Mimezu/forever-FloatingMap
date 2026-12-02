-- Floating Map's dungeon corridors (tests/Corridors.lua): the way through a dungeon on DungeonNav's
-- plan, learned from where you walk. No data of the game says where a dungeon's corridors are, so the
-- card learns them: while DungeonNav's plan is on it and its locator has a fresh fix, the cells you
-- go through (CELL yards) are kept, per dungeon and floor (FloatingMapDB.corridors[instance]), joined
-- along your way, and a floor change between two fixes close together is kept as stairs.
-- A route on the plan (Find) is an A* search over those cells: a learned cell costs 1, a cell inside
-- one of the plan's rooms (its box) ROOM, any other UNKNOWN; floors change on learned stairs (or, dearer,
-- where a room spans both; anywhere, dearest, between floors no stairs are known between). So a route works the first time (through the rooms, as the crow flies past
-- them) and follows the real corridors once you've walked them.
-- Positions are plan pixels (DungeonNav's w2p: world yards to plan pixels), floors DungeonNav's levels.
local _, ns = ...

local C = {}
ns.Corridors = C

C.CELL = 3                   -- yd
C.ROOM, C.UNKNOWN = 2.5, 8   -- a cell's cost: learned 1, in a room, elsewhere
C.STAIRS, C.ROOM_STAIRS, C.ANY_STAIRS = 2, 20, 80   -- a floor change: learned, in a room on both, anywhere
C.JOIN = 15                  -- yd: two fixes this close are joined (farther: a jump, a lost fix)
C.WEIGHT = 1.3               -- A* weighted: a little less short, much quicker
C.MAX = 60000                -- nodes looked at, at most (a hitch past that: the straight line instead)
local SPAN = 4096            -- (a key: (floor * SPAN + gx) * SPAN + gy)

local floor, sqrt, abs = math.floor, math.sqrt, math.abs
local function Clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function Has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end

-- plan pixels per yard (DungeonNav's w2p is a turn and a scale)
function C.Scale(map)
    local t = map.w2p
    return sqrt(abs(t[1] * t[5] - t[2] * t[4]))
end
local function Size(map) return C.CELL * C.Scale(map) end
local function Key(f, gx, gy) return (f * SPAN + gx) * SPAN + gy end
local function Unkey(k) return floor(k / (SPAN * SPAN)), floor(k / SPAN) % SPAN, k % SPAN end
C.Key, C.Unkey = Key, Unkey

-- the learned ways of a dungeon: { cells = { [key] = true }, stairs = { [key] = { [key] = true } } }
function C.Store(id, db)
    db = db or FloatingMapDB
    if type(db) ~= "table" or not id then return nil end
    db.corridors = type(db.corridors) == "table" and db.corridors or {}
    local s = db.corridors[id]
    if type(s) ~= "table" then s = { cells = {}, stairs = {} } db.corridors[id] = s end
    s.cells = type(s.cells) == "table" and s.cells or {}
    s.stairs = type(s.stairs) == "table" and s.stairs or {}
    return s
end

---------------------------------------------------------------------------
-- Learning: a fix (plan px, floor) after the last one: the cells between them kept
---------------------------------------------------------------------------
local last = {}              -- the last fix: { id, x, y, f }
function C.Learn(map, id, x, y, f, db)
    local s = C.Store(id, db)
    if not (s and x and y and f) then return end
    local size = Size(map)
    if size <= 0 then return end
    local gx, gy = floor(x / size), floor(y / size)
    if gx < 0 or gy < 0 or gx >= SPAN or gy >= SPAN then return end
    local k = Key(f, gx, gy)
    s.cells[k] = true
    local p = last
    if p.id == id and p.x then
        local d = sqrt((x - p.x) ^ 2 + (y - p.y) ^ 2) / C.Scale(map)
        if d <= C.JOIN and d > 0 then
            if p.f == f then
                -- (the cells along the way, half a cell apart)
                local steps = math.ceil(d / (C.CELL / 2))
                for i = 1, steps - 1 do
                    local t = i / steps
                    local cx, cy = floor((p.x + (x - p.x) * t) / size), floor((p.y + (y - p.y) * t) / size)
                    s.cells[Key(f, cx, cy)] = true
                end
            else
                -- (a floor changed between two fixes close together: stairs, both ways)
                local pk = Key(p.f, floor(p.x / size), floor(p.y / size))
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
-- The rooms: the cells inside each room's box (turned with it), per floor; made once per plan
---------------------------------------------------------------------------
local rooms = setmetatable({}, { __mode = "k" })
local function Rooms(map)
    local r = rooms[map]
    if r then return r end
    r = { cells = {}, floors = {} }
    local size = Size(map)
    for _, g in ipairs(map.groups or {}) do
        local box = g.box
        if box and g.levels then
            local hw, hh = box[3] / 2, box[4] / 2
            local cx, cy = box[1] + hw, box[2] + hh
            local a = math.rad(g.r or 0)
            local co, si = math.cos(a), math.sin(a)
            local reach = sqrt(hw * hw + hh * hh)
            for gx = floor((cx - reach) / size), floor((cx + reach) / size) do
                for gy = floor((cy - reach) / size), floor((cy + reach) / size) do
                    local dx, dy = (gx + 0.5) * size - cx, (gy + 0.5) * size - cy
                    dx, dy = dx * co + dy * si, dy * co - dx * si
                    if gx >= 0 and gy >= 0 and abs(dx) <= hw and abs(dy) <= hh then
                        for _, f in ipairs(g.levels) do
                            r.cells[Key(f, gx, gy)] = true
                            -- (a room on several floors: a place to change floor)
                            if #g.levels > 1 then r.floors[Key(0, gx, gy)] = g.levels end
                        end
                    end
                end
            end
        end
    end
    rooms[map] = r
    return r
end
C.Rooms = Rooms

---------------------------------------------------------------------------
-- The way: from (plan px, floor) to (plan px, floor) -> { { x, y, f }, ... } (plan px, cell middles,
-- its straight runs merged) or nil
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

function C.Find(map, id, from, to, db)
    local s = C.Store(id, db) or { cells = {}, stairs = {} }
    local r = Rooms(map)
    local size = Size(map)
    if size <= 0 then return nil end
    local W, H = math.ceil(map.w / size), math.ceil(map.h / size)
    local floors = math.max(1, #(map.levels or {}))
    local function Cell(p)
        return Clamp(floor(p.x / size), 0, W - 1), Clamp(floor(p.y / size), 0, H - 1), p.f or 1
    end
    local sx, sy, sf = Cell(from)
    local tx, ty, tf = Cell(to)
    local start, goal = Key(sf, sx, sy), Key(tf, tx, ty)
    local function Cost(k)
        if s.cells[k] then return 1 end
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
            local f, gx, gy = Unkey(k)
            d0 = dist[k]
            for i = 1, 8 do
                local nx, ny = gx + DX[i], gy + DY[i]
                if nx >= 0 and ny >= 0 and nx < W and ny < H then
                    local nk = Key(f, nx, ny)
                    if not done[nk] then
                        local c = (Cost(k) + Cost(nk)) / 2
                        Relax(nk, c * (i > 4 and DIAG or 1), nx, ny, f)
                    end
                end
            end
            -- (another floor: its learned stairs; else where a room spans both, dearer; else anywhere, dearest)
            for nk in pairs(s.stairs[k] or {}) do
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
    -- (back from the goal; then only the corners of the way kept)
    local cells = {}
    k = goal
    while k do
        table.insert(cells, 1, k)
        k = prev[k]
    end
    local out = {}
    for i, c in ipairs(cells) do
        local f, gx, gy = Unkey(c)
        local p = { (gx + 0.5) * size, (gy + 0.5) * size, f }
        local a, b = out[#out - 1], out[#out]
        if a and b and a[3] == f and b[3] == f and i < #cells
            and abs((b[1] - a[1]) * (p[2] - b[2]) - (b[2] - a[2]) * (p[1] - b[1])) < 1e-6 then
            out[#out] = p                     -- (still straight on: the middle point dropped)
        else
            out[#out + 1] = p
        end
    end
    -- (the ends exactly where asked)
    out[1] = { from.x, from.y, sf }
    if #out == 1 then out[2] = { to.x, to.y, tf } else out[#out] = { to.x, to.y, tf } end
    return out, seen
end
