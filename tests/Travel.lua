-- lua5.1 tests/Travel.lua (from the addon's folder): the route engine of its own, on its real data.
-- The planner along Elwynn's and Redridge's roads; the flight paths learned (ours and OpenMap's) in its
-- network; the guide: started, the game's waypoint set and tracked, kept per character, planned again
-- off the route, done there; flight masters' paths learned; the dungeon corridors' stairs.
-- (a sibling addon: next to this one, else in the live game folder, for a worktree elsewhere)
local function Sibling(rel)
    local f = io.open("../" .. rel, "rb")
    if f then f:close() return "../" .. rel end
    return "C:/games/World of Warcraft/_forever_/Interface/AddOns/" .. rel
end
local n = 0
local function check(ok, what) n = n + 1 assert(ok, what) end

-- the game, mocked: one zone (Elwynn-like) laid over the world, you on it
local frames = {}
_G.CreateFrame = function()
    local f = { scripts = {}, shown = true, events = {} }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:RegisterEvent(e) self.events[e] = true end
    frames[#frames + 1] = f
    return f
end
local now = 100
_G.GetTime = function() return now end
_G.C_Timer = { After = function(_, fn) fn() end }
_G.InCombatLockdown = function() return false end
_G.UnitOnTaxi = function() return false end
_G.UnitFactionGroup = function() return "Alliance" end
_G.UnitLevel = function() return 30 end
_G.UnitClass = function() return "Warrior", "WARRIOR" end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.CreateVector2D = function(x, y) return { x, y, GetXY = function(self) return self[1], self[2] end } end
-- the zone: world x = -8000 - 4000 my, y = 1000 - 4000 mx
local function World(mx, my) return -8000 - 4000 * my, 1000 - 4000 * mx end
local function MapOf(x, y) return (1000 - y) / 4000, (-8000 - x) / 4000 end
local you = { MapOf(-9464, 62) }                           -- (Goldshire)
local waypoint, tracked
_G.C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetPlayerMapPosition = function() return CreateVector2D(you[1], you[2]) end,
    GetWorldPosFromMapPos = function(_, p) local x, y = World(p[1], p[2]) return 0, CreateVector2D(x, y) end,
    GetMapPosFromWorldPos = function(_, p) local mx, my = MapOf(p[1], p[2]) return 1429, CreateVector2D(mx, my) end,
    GetMapInfo = function() return { name = "Elwynn Forest" } end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(p) waypoint = p end,
    GetUserWaypoint = function() return waypoint end,
    ClearUserWaypoint = function() waypoint = nil end,
}
_G.UiMapPoint = { CreateFromCoordinates = function(id, x, y) return { uiMapID = id, position = CreateVector2D(x, y) } end }
_G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) tracked = on end }
-- (Lua 5.1 has no bit library: the game's, enough for the factions)
_G.bit = { band = function(a, b) local r, k = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + k end a, b, k = math.floor(a / 2), math.floor(b / 2), k * 2 end return r end }

local ns, guideFrom = {}, nil
for _, f in ipairs({ "Pure.lua", "Travel/Data/Flights.lua", "Travel/Data/Transports.lua", "Travel/Data/Passages.lua",
    "Travel/Data/Roads.lua", "Travel/Graph.lua", "Travel/Roads.lua", "Travel/Nav.lua", "Travel/Planner.lua",
    "Travel/Guide.lua", "Travel/Corridors.lua" }) do
    if f == "Travel/Guide.lua" then guideFrom = #frames + 1 end
    assert(loadfile(f))("FloatingMap", ns)
end
local G, Pl, T, C = ns.TravelGraph, ns.TravelPlanner, ns.Travel, ns.Corridors
local events
for _, f in ipairs(frames) do if f.events.PLAYER_LOGIN then events = f end end
local ticker = frames[guideFrom]                          -- (the guide's first frame: its second's tick)

---------------------------------------------------------------------------
-- The planner, on the roads
---------------------------------------------------------------------------
local here = Pl.PlayerPoint()
check(here and here.cont == 0 and math.abs(here.x + 9464) < 0.01, "you, in the world")
local lakeshire = { cont = 0, x = -9429, y = -2231 }
local plan = Pl.Find({ cont = 0, x = here.x, y = here.y }, { cont = 0, x = lakeshire.x, y = lakeshire.y })
check(plan and #plan.legs >= 1, "a route from Goldshire to Lakeshire")
local walk = plan.legs[1]
check(walk.kind == "walk" and #walk.points > 10, "a walk along the roads: " .. #walk.points .. " points")
check(plan.secs > 2300 / 14 and plan.secs < 3500 / 7 * 1.3, "its time about right: " .. math.floor(plan.secs) .. " s")
check(plan.roads == true, "the roads followed")

---------------------------------------------------------------------------
-- The flight network: the paths learned, ours and OpenMap's
---------------------------------------------------------------------------
FloatingMapCharDB = {}
check(G.Build().known == 0, "nothing learned yet: no flight lands")
FloatingMapCharDB.flightsKnown = { ["Stormwind, Elwynn"] = true }
_G.OpenMap = { GetModule = function() return { char = { flightsKnown = { ["Lakeshire, Redridge"] = true } }, db = {} } end }
local g = G.Build()
check(g.known == 2 and g.nodes.f2.known and g.nodes.f5.known, "ours and OpenMap's both count: Stormwind, Lakeshire")
local fly = Pl.Find({ cont = 0, x = -8840, y = 470 }, { cont = 0, x = -9430, y = -2225 })
local kinds = {}
for _, leg in ipairs(fly.legs) do kinds[#kinds + 1] = leg.kind end
check(table.concat(kinds, " "):find("flight"), "Stormwind to Lakeshire: a flight: " .. table.concat(kinds, " "))
_G.OpenMap = nil
FloatingMapCharDB.flightsKnown = nil
-- a flight master's map opens: its learned paths kept for this character
_G.NumTaxiNodes = function() return 3 end
local NODES = { { "Stormwind, Elwynn", "CURRENT" }, { "Sentinel Hill, Westfall", "REACHABLE" }, { "Darkshire, Duskwood", "NONE" } }
_G.TaxiNodeName = function(i) return NODES[i][1] end
_G.TaxiNodeGetType = function(i) return NODES[i][2] end
events.scripts.OnEvent(events, "PLAYER_LOGIN")
events.scripts.OnEvent(events, "TAXIMAP_OPENED")
local known = FloatingMapCharDB.flightsKnown
check(known["Stormwind, Elwynn"] and known["Sentinel Hill, Westfall"] and not known["Darkshire, Duskwood"], "learned at a flight master")
-- a list carried over from another character: what the map says is not learned heals to false
known["Darkshire, Duskwood"] = true
events.scripts.OnEvent(events, "TAXIMAP_OPENED")
check(known["Darkshire, Duskwood"] == false, "not learned on the map: marked false")
_G.OpenMap = { GetModule = function() return { char = { flightsKnown = { ["Darkshire, Duskwood"] = true } }, db = {} } end }
check(G.Build().known == 2, "false in ours wins over OpenMap's list")
_G.OpenMap = nil
-- the save carries its character: another one's loses flights and route
local guid = "Player-1-A"
_G.UnitGUID = function(unit) return unit == "player" and guid or nil end
events.scripts.OnEvent(events, "PLAYER_LOGIN")
check(FloatingMapCharDB.guid == "Player-1-A" and FloatingMapCharDB.flightsKnown, "stamped, its own flights kept")
guid = "Player-1-B"
FloatingMapCharDB.route = { cont = 0, x = 1, y = 1, name = "Far" }
events.scripts.OnEvent(events, "PLAYER_LOGIN")
check(FloatingMapCharDB.guid == "Player-1-B" and FloatingMapCharDB.flightsKnown == nil and FloatingMapCharDB.route == nil, "another character's save: flights and route cleared")
_G.UnitGUID = nil
FloatingMapCharDB.flightsKnown, FloatingMapCharDB.guid = nil, nil

---------------------------------------------------------------------------
-- The guide
---------------------------------------------------------------------------
local changes = 0
T.onChange = function() changes = changes + 1 end
local ok = T.Go({ cont = 0, x = lakeshire.x, y = lakeshire.y, name = "Lakeshire" })
check(ok and T.Active(), "started")
local p, index, proj, goal = T.Live()
check(index == 1 and goal.name == "Lakeshire" and changes > 0, "its plan, its first step, the card told")
check(waypoint and waypoint.uiMapID == 1429 and tracked == true, "the game's waypoint set and tracked")
local wx, wy = waypoint.position:GetXY()
local ax, ay = World(wx, wy)
check(math.sqrt((ax - here.x) ^ 2 + (ay - here.y) ^ 2) < 260, "a walk: the waypoint ahead on the road, not at the end")
check(FloatingMapCharDB.route and FloatingMapCharDB.route.name == "Lakeshire", "kept for this character")
check(T.Remaining() > 0 and T.GoalName(goal) == "Lakeshire", "its time left, its name")
-- a second: where you are on the walk
ticker.scripts.OnUpdate(ticker, 1)
_, _, proj = T.Live()
check(proj and proj.j >= 1 and proj.dist < 150, "you on its line")
-- off the route for 3 s: planned again from there
local before = T.Live()
you[1], you[2] = MapOf(-9900, -400)
for _ = 1, 4 do now = now + 11 ticker.scripts.OnUpdate(ticker, 1) end
check(T.Active() and T.Live() ~= before, "off the route: planned again")
-- there: done, the waypoint gone, nothing kept
you[1], you[2] = MapOf(lakeshire.x + 5, lakeshire.y)
ticker.scripts.OnUpdate(ticker, 1)
check(not T.Active() and waypoint == nil and FloatingMapCharDB.route == nil, "there: done, the waypoint cleared")
-- already there: nothing to do
check(select(2, T.Go({ cont = 0, x = lakeshire.x, y = lakeshire.y })) == "here", "already there: no route")
-- after a /reload: the destination kept is planned again
you[1], you[2] = MapOf(-9464, 62)
FloatingMapCharDB = { route = { cont = 0, x = lakeshire.x, y = lakeshire.y, name = "Lakeshire" } }
events.scripts.OnEvent(events, "PLAYER_LOGIN")
check(T.Active() and select(4, T.Live()).name == "Lakeshire", "after a reload: on its way again")
T.Cancel()
check(not T.Active() and FloatingMapCharDB.route == nil, "cancelled: nothing kept")
-- after a /reload where you aren't found yet (a dungeon): kept, planned at the next zone change
local best = C_Map.GetBestMapForUnit
C_Map.GetBestMapForUnit = function() return nil end
FloatingMapCharDB = { route = { cont = 0, x = lakeshire.x, y = lakeshire.y, name = "Lakeshire" } }
events.scripts.OnEvent(events, "PLAYER_LOGIN")
check(not T.Active() and FloatingMapCharDB.route ~= nil, "not found after a reload: the destination kept")
C_Map.GetBestMapForUnit = best
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")
check(T.Active() and select(4, T.Live()).name == "Lakeshire", "found at the next zone: on its way again")
T.Cancel()

---------------------------------------------------------------------------
-- The dungeon corridors: stairs learned between floors, a way across floors through them
---------------------------------------------------------------------------
local map = { w = 400, h = 200, w2p = { 2, 0, 0, 0, 2, 0 }, levels = { {}, {} }, groups = {} }
local db = {}
-- floor 1: along the top; stairs at its right end up to floor 2; floor 2: back left along the top
for x = 20, 380, 4 do C.Learn(map, 9, x, 20, 1, db) end
C.Learn(map, 9, 382, 22, 2, db)
for x = 380, 20, -4 do C.Learn(map, 9, x, 20, 2, db) end
local stairs = 0
for _ in pairs(db.corridors[9].stairs) do stairs = stairs + 1 end
check(stairs == 2, "stairs learned, both ways")
local way = C.Find(map, 9, { x = 20, y = 20, f = 1 }, { x = 30, y = 20, f = 2 }, db)
local far = 0
for _, q in ipairs(way) do if q[1] > far then far = q[1] end end
check(way[1][3] == 1 and way[#way][3] == 2 and far > 370, "to the floor above: by the stairs at the far end")
C.Forget()
-- a jump (a lost fix) isn't joined
local db2 = {}
C.Learn(map, 9, 20, 20, 1, db2)
C.Learn(map, 9, 200, 20, 1, db2)
local cells = 0
for _ in pairs(db2.corridors[9].cells) do cells = cells + 1 end
check(cells == 2, "two fixes far apart: not joined")

-- The floor drawn in the game's pictures (Data/DungeonFloors.lua), on DungeonNav's own plans: a way that
-- stays on it, before anything's learned
assert(loadfile(Sibling("DungeonNav/Data.lua")))()
assert(loadfile("Travel/Data/DungeonFloors.lua"))("FloatingMap", ns)
local function OnFloor(m, id, way)
    -- (every 1.5 yd along the way, on drawn floor or a cell next to it)
    local g = C.Grid(m, id)
    local bad, total = 0, 0
    for i = 2, #way do
        local a, b = way[i - 1], way[i]
        local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
        local steps = math.max(1, math.ceil(len / (1.5 * C.Scale(m))))
        for s = 0, steps do
            local x, y = a[1] + (b[1] - a[1]) * s / steps, a[2] + (b[2] - a[2]) * s / steps
            local gx, gy = C.Cell(m, id, x, y)
            local near = false
            for dx = -1, 1 do for dy = -1, 1 do
                if g.drawn[C.Key(a[3], gx + dx, gy + dy)] then near = true end
            end end
            total = total + 1
            if not near then bad = bad + 1 end
        end
    end
    return bad, total
end
local stockade = DungeonNavData[34]
check(C.Grid(stockade, 34).has, "the Stockade: its floor drawn")
check(C.FloorAt(stockade, 34, 300, 130, 1) == 1 and C.FloorAt(stockade, 34, 600, 450) == nil, "on its floor, off it")
local clock = os.clock()
local way = C.Find(stockade, 34, { x = 88, y = 88, f = 1 }, { x = 515, y = 183, f = 1 }, {})
local secs = os.clock() - clock
check(way and #way >= 3, "west room to east room: a way, " .. (way and #way or 0) .. " corners, " .. math.floor(secs * 1000) .. " ms")
local bad, total = OnFloor(stockade, 34, way)
check(bad == 0, "on the drawn floor all the way: " .. bad .. " of " .. total .. " off")
-- Blackrock Depths, end to end: a long way in reasonable time
local brd = DungeonNavData[230]
local g = C.Grid(brd, 230)
local function AnyFloor(fx, fy)
    for r = 0, 40 do for dx = -r, r do for dy = -r, r do
        local x, y = fx + dx * g.size, fy + dy * g.size
        local f = C.FloorAt(brd, 230, x, y) if f then return x, y, f end
    end end end
end
local ax, ay, af = AnyFloor(brd.w * 0.75, brd.h * 0.08)
local bx, by, bf = AnyFloor(brd.w * 0.3, brd.h * 0.8)
clock = os.clock()
local long = C.Find(brd, 230, { x = ax, y = ay, f = af }, { x = bx, y = by, f = bf }, {})
secs = os.clock() - clock
check(long and secs < 1.5, "Blackrock Depths end to end: " .. (long and #long or 0) .. " corners in " .. math.floor(secs * 1000) .. " ms")

-- The way searched a slice a frame (Route.lua): set, the straight line at once; found over frames, the same
-- way as in one go; the old way kept meanwhile; cleared, the search stops
local ms = 0
_G.debugprofilestop = function() ms = ms + 1 return ms end         -- (each read: 1 ms later)
local frameAt = #frames + 1
assert(loadfile("Route.lua"))("FloatingMap", ns)
local Rt = ns.Route
Rt.FIRST, Rt.SLICE = 1, 1                                       -- (a pause each 128 cells)
local plain = C.Find(brd, 230, { x = ax, y = ay, f = af }, { x = bx, y = by, f = bf }, {})
local changed = 0
Rt.onChange = function() changed = changed + 1 end
local here = { x = ax / brd.w, y = ay / brd.h, f = af }
local goal = { space = "plan", id = 230, x = bx / brd.w, y = by / brd.h, f = bf }
check(Rt.Go(goal, { map = brd, here = here, now = 0 }), "a dungeon route set")
local function Pts() return Rt.Current("plan", 230).legs[1].points end
check(Rt.Searching() and #Pts() == 2, "searching: the straight line meanwhile")
local driver = frames[frameAt]
local steps = 0
while Rt.Searching() and steps < 10000 do driver.scripts.OnUpdate() steps = steps + 1 end
check(not Rt.Searching() and steps > 5 and changed == 1, "found over " .. steps .. " frames, the card told once")
local got = Pts()
local same = #got == #plain
for i = 1, #plain do same = same and math.abs(got[i].x * brd.w - plain[i][1]) < 1e-6 and math.abs(got[i].y * brd.h - plain[i][2]) < 1e-6 end
check(same, "the same way as in one go: " .. #got .. " corners")
Rt.Go(goal, { map = brd, here = here, now = 0 })
check(Rt.Searching() and Rt.Clear("plan") and not Rt.Searching(), "cleared: the search stops")
-- no way found (the search gave up): the straight line, and not searched again for FAILED_GAP s
local max = C.MAX
C.MAX = 50
Rt.Go(goal, { map = brd, here = here, now = 0 })
while Rt.Searching() do driver.scripts.OnUpdate() end
local r = Rt.Current("plan", 230).plan
check(r.failed and #Pts() == 2, "no way: the straight line, marked")
local off = { x = (here.x + goal.x) / 2 + 0.2, y = (here.y + goal.y) / 2, f = here.f }
local before = changed
Rt.PlanTick(brd, 230, off, 10)
check(changed == before, "off it 10 s later: not searched again")
Rt.PlanTick(brd, 230, off, 31)
check(changed == before + 1, "30 s later: searched again")
C.MAX = max
Rt.Clear("plan")
_G.debugprofilestop = nil

io.write(("FloatingMap travel: %d checks ok\n"):format(n))
