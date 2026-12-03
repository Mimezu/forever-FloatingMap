-- FloatingMap's route to here (tests/Route.lua): what the card asks for and draws. Set on the card (a
-- right-click, or R3 on the pad's reticle); again on the destination clears it. Drawn on the card only.
-- Outdoors: Travel/ (the planner: roads, your flight paths, boats, zeppelins, the Darnassus portal and
-- the Deeprun Tram, the walking grid; the guide: the steps and the game's arrow).
-- In a dungeon, on DungeonNav's plan: Travel/Corridors.lua's way (learned from your walks, the plan's
-- rooms till then), followed as you go: planned again when you leave it, cleared when you get there.
local _, ns = ...

local Rt = {}
ns.Route = Rt

-- the lines' colours, one per kind of step (OpenMap On Gamepad's)
Rt.COLORS = {
    walk = { 0.95, 0.95, 0.95 }, flight = { 0.95, 0.78, 0.35 }, boat = { 0.30, 0.55, 0.95 },
    zeppelin = { 0.90, 0.25, 0.20 }, portal = { 0.70, 0.40, 0.95 }, tram = { 0.60, 0.68, 0.78 },
}
Rt.REACH = 6                 -- yd: there, in a dungeon
Rt.OFF = 10                  -- yd off the way in a dungeon...
Rt.REPLAN_GAP = 4            -- s: ... planned again, at most this often (a long way takes a tenth of a second)
Rt.FAILED_GAP = 30           -- s: ... after a search that found no way (it looked at 60000 cells)

local dungeon                -- the route on DungeonNav's plan: { goal, legs, proj, progress, at }

local function Call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(f, ...)
    if ok then return a, b, c, d end
    return nil
end

---------------------------------------------------------------------------
-- In a dungeon: the way on the plan
---------------------------------------------------------------------------
-- (the way from `here` to the goal, as one walk in 0..1 of the plan; pause: called now and then by the
-- search, see Search below)
local function Way(map, id, here, goal, pause)
    local C = ns.Corridors
    local from = { x = here.x * map.w, y = here.y * map.h, f = here.f }
    local to = { x = goal.x * map.w, y = goal.y * map.h, f = goal.f }
    local pts = C and C.Find(map, id, from, to, nil, pause) or nil
    local out = {}
    if pts then
        for i, p in ipairs(pts) do out[i] = { x = p[1] / map.w, y = p[2] / map.h, f = p[3] } end
    else
        out = { { x = here.x, y = here.y, f = here.f }, { x = goal.x, y = goal.y, f = goal.f } }
    end
    return { { kind = "walk", points = out, from = out[1], to = out[#out] } }, pts ~= nil
end

-- yards between two points of DungeonNav's plan (0..1), from its world -> plan sum (w2p)
function Rt.PlanYards(map, ax, ay, bx, by)
    local t = map.w2p
    local k = math.sqrt(math.abs(t[1] * t[5] - t[2] * t[4]))
    if k == 0 then return nil end
    local dx, dy = (ax - bx) * map.w, (ay - by) * map.h
    return math.sqrt(dx * dx + dy * dy) / k
end

-- you on the way: the nearest point of it (j: the segment), never back past where you were
local function Project(r, map, x, y)
    local pts = r.legs[1].points
    local best, bj, bx, by = math.huge, r.progress or 1, nil, nil
    for j = r.progress or 1, #pts - 1 do
        local a, b = pts[j], pts[j + 1]
        local dx, dy = (b.x - a.x) * map.w, (b.y - a.y) * map.h
        local len2 = dx * dx + dy * dy
        local t = len2 > 0 and (((x - a.x) * map.w) * dx + ((y - a.y) * map.h) * dy) / len2 or 0
        t = math.max(0, math.min(1, t))
        local px, py = a.x + t * (b.x - a.x), a.y + t * (b.y - a.y)
        local d = Rt.PlanYards(map, x, y, px, py) or 0
        if d < best then best, bj, bx, by = d, j, px, py end
    end
    r.progress = bj
    r.proj = { j = bj, x = bx or x, y = by or y }
    return best
end

-- The search for a way, a slice of each frame (a long or impossible way looks at up to 60000 cells:
-- over a second in one go): SLICE ms a frame, FIRST ms at once when it starts (most ways are found in
-- that, so drawn at once as before). Meanwhile the way it replaces stays (a new route: the straight
-- line). Without the game's clock (tests): in one go.
Rt.SLICE, Rt.FIRST = 6, 20   -- ms
local clock = rawget(_G, "debugprofilestop")
local search                 -- { co, r (the route it's for), map, here, t0, slice }
local driver
local function Pause()
    local s = search
    if not (clock and s and s.t0 and coroutine.running()) then return end
    if clock() - s.t0 >= s.slice then coroutine.yield() end
end
local function Step(s, slice)
    s.t0, s.slice = clock and clock(), slice
    local ok, legs, found = coroutine.resume(s.co)
    if not ok then
        search = nil
        if geterrorhandler then geterrorhandler()(legs) end
    elseif coroutine.status(s.co) == "dead" then
        search = nil
        local r = s.r
        if dungeon == r then
            r.legs, r.progress, r.proj, r.failed = legs, nil, nil, not found
            Project(r, s.map, s.here.x, s.here.y)
            if Rt.onChange then Call(Rt.onChange) end
        end
    end
    if driver then if search then driver:Show() else driver:Hide() end end
end
local function Search(r, map, id, here, goal)
    search = { r = r, map = map, here = here }
    search.co = coroutine.create(function() return Way(map, id, here, goal, Pause) end)
    if not driver and CreateFrame then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", function() if search then Step(search, Rt.SLICE) else driver:Hide() end end)
    end
    Step(search, Rt.FIRST)
end
function Rt.Searching() return search ~= nil end

-- each second while DungeonNav's plan is on the card (here: { x, y (0..1), f (floor) }, or nil): there ->
-- cleared; far off the way -> planned again. The yards left, or nil.
function Rt.PlanTick(map, id, here, now)
    local r = dungeon
    if not (r and r.goal.id == id and here and map) then return nil end
    local g = r.goal
    local left = Rt.PlanYards(map, here.x, here.y, g.x, g.y)
    if left and left <= Rt.REACH and (here.f == nil or g.f == nil or here.f == g.f) then
        dungeon, search = nil, nil
        if PlaySound then Call(PlaySound, SOUNDKIT and SOUNDKIT.MAP_PING or 3175, "Master") end
        return nil
    end
    local off = Project(r, map, here.x, here.y)
    if off > Rt.OFF and (now or 0) - (r.at or 0) >= (r.failed and Rt.FAILED_GAP or Rt.REPLAN_GAP) and not search then
        r.at = now or 0
        Search(r, map, id, here, g)
    end
    -- (the way left, along it)
    local pts, p = r.legs[1].points, r.proj
    if not p then return left end
    local yd = Rt.PlanYards(map, p.x, p.y, pts[p.j + 1].x, pts[p.j + 1].y) or 0
    for k = p.j + 1, #pts - 1 do yd = yd + (Rt.PlanYards(map, pts[k].x, pts[k].y, pts[k + 1].x, pts[k + 1].y) or 0) end
    return yd
end

---------------------------------------------------------------------------
-- Set, clear, read
---------------------------------------------------------------------------
-- A route to `goal`: { space = "world", cont, x, y (yards), map, mx, my (on a map), name } or
-- { space = "plan", id (the instance), x, y (0..1 on DungeonNav's plan), f (its floor), name } with
-- `ctx` = { map = DungeonNav's plan, here = you on it }. True: set.
function Rt.Go(goal, ctx)
    if not goal then return false end
    if goal.space == "world" then
        local T = ns.Travel
        return T and T.Go(goal) or false
    end
    if not (ctx and ctx.map and ctx.here) then return false end
    -- (the straight line till the way is found: at once, mostly)
    local h = ctx.here
    local line = { { x = h.x, y = h.y, f = h.f }, { x = goal.x, y = goal.y, f = goal.f } }
    dungeon = { goal = goal, legs = { { kind = "walk", points = line, from = line[1], to = line[2] } }, at = ctx.now or 0 }
    Project(dungeon, ctx.map, h.x, h.y)
    Search(dungeon, ctx.map, goal.id, h, goal)
    return true
end

-- the route drawn in this space (id: the dungeon shown), in one table filled again each frame:
-- { legs, index, proj, goal, world (its points in world yards; else 0..1 of the plan) }
local cur = {}
function Rt.Current(space, id)
    if space == "plan" then
        local r = dungeon
        if not (r and r.goal.id == id) then return nil end
        cur.plan, cur.legs, cur.index, cur.proj, cur.goal, cur.world = r, r.legs, 1, r.proj, r.goal, false
        return cur
    end
    if space ~= "world" then return nil end
    local T = ns.Travel
    if not (T and T.Active()) then return nil end
    local plan, index, proj, goal = T.Live()
    if not (type(plan) == "table" and #plan.legs > 0) then return nil end
    cur.plan, cur.legs, cur.index, cur.proj, cur.world = plan, plan.legs, index or 1, proj, true
    cur.goal = goal or plan.legs[#plan.legs].to
    return cur
end
function Rt.Remaining(c)
    if not (c and c.world and ns.Travel) then return nil end
    return ns.Travel.Remaining()
end
function Rt.GoalName(c)
    local g = c and c.goal
    if not g then return nil end
    if c.world and ns.Travel then return ns.Travel.GoalName(g) end
    return g.name
end

-- a step's line ({ { x = , y = }, ... }: world yards of its continent, or 0..1 of the plan); nil: a sea
-- crossing (OpenMap On Gamepad's Route.Geometry: a walk's line, a flight's real paths, else straight)
function Rt.Geometry(leg)
    if leg.geom ~= nil then return leg.geom or nil end
    local geom = false
    if leg.kind == "walk" and leg.points and #leg.points >= 2 then
        geom = leg.points
    elseif leg.kind == "flight" and leg.paths then
        geom = {}
        for _, path in ipairs(leg.paths) do
            local p = path[5]
            if type(p) == "table" then
                for k = 1, #p - 1, 2 do
                    local last = geom[#geom]
                    if not (last and last.x == p[k] and last.y == p[k + 1]) then geom[#geom + 1] = { x = p[k], y = p[k + 1] } end
                end
            end
        end
        if #geom < 2 then geom = false end
    end
    if not geom and leg.from and leg.to and leg.from.cont == leg.to.cont then
        geom = { { x = leg.from.x, y = leg.from.y }, { x = leg.to.x, y = leg.to.y } }
    end
    -- (a walk's line changes when the walking grid refines it: not kept)
    if leg.kind ~= "walk" then leg.geom = geom end
    return geom or nil
end

function Rt.Clear(space)
    if space == "plan" then
        local was = dungeon ~= nil
        dungeon, search = nil, nil
        return was
    end
    local T = ns.Travel
    if T and T.Active() then T.Cancel() return true end
    return false
end
