-- Floating Map's guide: a route followed as you go (ns.Travel). Adapted from OpenMap On Gamepad 0.6.2
-- by nolwe (Travel/Guide.lua, GPL-3.0-or-later): its steps, its waypoint ahead on the road, its
-- precise walks from the walking grid, its replan off the route. Without its queue, group, quest,
-- corpse and panel parts. See LICENSE.
--   T.Go(goal) -> true, or false and why ("here", "no route", "unknown")  goal: { cont, x, y (world
--     yards), map, mx, my (when on a map), name }
--   T.Cancel(), T.Active(), T.Live() -> plan, index, proj, goal; T.Remaining() -> s; T.GoalName(goal)
--   T.onChange: called when the route or its step changes (the card draws it again)
-- The current step puts the game's own waypoint at its end (a flight master, a dock, the destination;
-- on a walk, a little ahead on the road), tracked so the game's arrow points there. Every second: a
-- step reached -> the next; in flight, nothing till landing; off a walk for 3 s -> planned again; the
-- destination reached -> done. Kept per character (FloatingMapCharDB.route): planned again after a
-- /reload. Flight masters' learned paths and direct flights' times are learned here too.
local _, ns = ...
local G = ns.TravelGraph
local Pl = ns.TravelPlanner

local T = {}
ns.Travel = T

local REACH = { walk = 30, flight = 90, boat = 70, zeppelin = 70, portal = 40, tram = 40 }   -- yd: a step's end reached
local GOAL_REACH = 25        -- yd: there
local TICK = 1               -- s
local RESUME_DELAY = 3       -- s after logging in
local OFF_ROUTE = 150        -- yd off a walk's line...
local OFF_TICKS = 3          -- ... for so many seconds: planned again
local REPLAN_GAP = 10        -- s between two replans
local AHEAD = 200            -- yd: a walk's waypoint, ahead of you on the line
local MOVE = 60              -- yd: set again only once it moved that far
local WINDOW = 40            -- the line's segments looked at past the last one reached
local INSET = 90             -- yd: a second search starts and ends that far inside the line...
local MIN_INSET_LEG = 300    -- yd: ... for a walk at least that long

local state                  -- { plan, index, goal, progress, proj, target, off, taxi }
local lastWaypoint           -- { mapID, x, y }: the waypoint we set
local aimPending = false     -- (to set after the fight)
local lastReplan = -REPLAN_GAP
local cancelSearch

local function Changed() if T.onChange then pcall(T.onChange) end end
local function Say(msg) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cfff5cc6bFloating Map|r " .. msg) end end

---------------------------------------------------------------------------
-- The goal, kept per character
---------------------------------------------------------------------------
local function Copy(goal)
    return { cont = goal.cont, x = goal.x, y = goal.y, map = goal.map, mx = goal.mx, my = goal.my, name = goal.name }
end
local function Valid(g) return type(g) == "table" and type(g.cont) == "number" and type(g.x) == "number" and type(g.y) == "number" end
local function Save(goal)
    if type(FloatingMapCharDB) ~= "table" then return end
    FloatingMapCharDB.route = goal and Copy(goal) or nil
end

function T.GoalName(goal)
    if not goal then return "" end
    return goal.name or Pl.ZoneName(goal) or "Destination"
end

---------------------------------------------------------------------------
-- The waypoint: the step's end; on a walk, AHEAD yd ahead of you on its line (from the point of the
-- line nearest you, never going back), so the arrow follows the road's bends
---------------------------------------------------------------------------
local function Project(ax, ay, bx, by, x, y)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local t = len2 > 0 and ((x - ax) * dx + (y - ay) * dy) / len2 or 0
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local px, py = ax + t * dx, ay + t * dy
    return t, (x - px) * (x - px) + (y - py) * (y - py)
end

local function Target(leg, here)
    local pts = leg.points
    if leg.kind ~= "walk" or not (pts and #pts >= 2 and here and here.cont == leg.from.cont) then
        state.proj = nil
        return leg.to
    end
    local from = state.progress or 1
    local bestJ, bestT, bestD = from, 0, math.huge
    local function Scan(j0, j1)
        for j = j0, j1 do
            local t, d2 = Project(pts[j].x, pts[j].y, pts[j + 1].x, pts[j + 1].y, here.x, here.y)
            if d2 < bestD then bestJ, bestT, bestD = j, t, d2 end
        end
    end
    Scan(from, math.min(#pts - 1, from + WINDOW))
    if bestD > 150 * 150 then Scan(from, #pts - 1) end
    state.progress = bestJ
    local a, b = pts[bestJ], pts[bestJ + 1]
    local x, y = a.x + bestT * (b.x - a.x), a.y + bestT * (b.y - a.y)
    -- (where you are on it: for the line on the card, the time left, how far off it you are)
    state.proj = { j = bestJ, x = x, y = y, dist = math.sqrt(bestD), px = here.x, py = here.y }
    local left, j = AHEAD, bestJ
    while j < #pts do
        local nx, ny = pts[j + 1].x, pts[j + 1].y
        local seg = math.sqrt((nx - x) * (nx - x) + (ny - y) * (ny - y))
        if seg >= left then
            local f = seg > 0 and left / seg or 0
            return { cont = leg.from.cont, x = x + (nx - x) * f, y = y + (ny - y) * f }
        end
        left = left - seg
        x, y, j = nx, ny, j + 1
    end
    return leg.to
end

-- the game's waypoint, still the one we set
local function OurWaypoint()
    if not (lastWaypoint and C_Map and C_Map.GetUserWaypoint) then return false end
    local ok, p = pcall(C_Map.GetUserWaypoint)
    if not (ok and type(p) == "table" and p.uiMapID == lastWaypoint[1] and p.position) then return false end
    local okXY, x, y = pcall(p.position.GetXY, p.position)
    return okXY and x ~= nil and math.abs(x - lastWaypoint[2]) < 0.002 and math.abs(y - lastWaypoint[3]) < 0.002
end

local function Aim()
    if not state then return end
    local leg = state.plan.legs[state.index]
    if not leg then return end
    if InCombatLockdown and InCombatLockdown() then aimPending = true return end
    aimPending = false
    local target = Target(leg, Pl.PlayerPoint())
    state.target = target
    local mapID, mx, my = Pl.MapPoint(target)
    if not (mapID and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then return end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, mx, my))
    if ok then
        lastWaypoint = { mapID, mx, my }
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    end
end

local function FollowWalk(here)
    local leg = state.plan.legs[state.index]
    if not (leg and leg.kind == "walk" and leg.points) then state.proj = nil return end
    local target = Target(leg, here)
    if InCombatLockdown and InCombatLockdown() then return end
    local last = state.target
    if last == target then return end
    if last and last.cont == target.cont and G.Dist(last, target) < MOVE then return end
    Aim()
end

---------------------------------------------------------------------------
-- The time left: the step under way (a walk: its share left; in the air: the flight left), then the rest
---------------------------------------------------------------------------
local function LegLength(leg)
    if not leg.length then
        local pts, total = leg.points, 0
        for i = 2, #pts do
            local dx, dy = pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y
            total = total + math.sqrt(dx * dx + dy * dy)
        end
        leg.length = total
    end
    return leg.length
end
local function WalkLeft(leg, p)
    local pts = leg.points
    local nx, ny = pts[p.j + 1].x, pts[p.j + 1].y
    local rest = math.sqrt((nx - p.x) * (nx - p.x) + (ny - p.y) * (ny - p.y))
    for i = p.j + 1, #pts - 1 do
        local dx, dy = pts[i + 1].x - pts[i].x, pts[i + 1].y - pts[i].y
        rest = rest + math.sqrt(dx * dx + dy * dy)
    end
    return rest
end
local function FlightLeft()
    local taxi = state and state.taxi
    local leg = state and state.plan.legs[state.index]
    if not (taxi and leg and leg.kind == "flight") then return end
    local total = math.max(1, leg.secs - G.TAKEOFF)
    return math.max(0, total - (GetTime() - taxi.start)), total
end
function T.Remaining()
    if not state then return nil end
    local legs = state.plan.legs
    local total = 0
    for i = state.index, #legs do total = total + legs[i].secs end
    local leg, p = legs[state.index], state.proj
    if leg and leg.kind == "walk" and leg.points and p then
        local len = LegLength(leg)
        if len > 0 then total = total - leg.secs + leg.secs * math.min(1, WalkLeft(leg, p) / len) end
    elseif leg and leg.kind == "flight" and state.taxi then
        local left = FlightLeft()
        if left then total = total - leg.secs + left end
    end
    return total
end

function T.Active() return state ~= nil end
function T.Live()
    if not state then return end
    return state.plan, state.index, state.proj, state.goal
end

---------------------------------------------------------------------------
-- The precise walks (Nav.lua): the route starts on its estimate by the roads, then each walk, one after
-- the other (the current one first, from where you are), is searched on the walking grid in the
-- background. A path found replaces the walk's line, its time and the waypoint; else the estimate stays.
---------------------------------------------------------------------------
local function StopSearch()
    if cancelSearch then cancelSearch() end
    cancelSearch = nil
end

local function Along(points, d, fromEnd)
    local n = #points
    local first, last, step = 1, n, 1
    if fromEnd then first, last, step = n, 1, -1 end
    local left = d
    for i = first, last - step, step do
        local a, b = points[i], points[i + step]
        local seg = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y))
        if seg >= left then
            local f = seg > 0 and left / seg or 0
            return { x = a.x + (b.x - a.x) * f, y = a.y + (b.y - a.y) * f }, i + step
        end
        left = left - seg
    end
end

local function Replace(leg, i, points, secs)
    local plan = state.plan
    leg.points, leg.secs = points, secs
    leg.length = nil
    local total = 0
    for _, l in ipairs(plan.legs) do total = total + l.secs end
    plan.secs = total
    if i == state.index then
        state.progress, state.target, state.proj = nil, nil, nil
        Aim()
    end
    Changed()
end

local Refine

-- No path on the grid: the start or end may be on a small floor left out (a jetty, a platform). A
-- second search starts and ends a little inside the estimated line, its ends joined to it; else the
-- walk is planned again by the roads, the straight line much dearer (Planner.WalkEstimate).
local function Failed(leg, i, from, mine)
    local Nav = ns.TravelNav
    local pts = leg.points
    if leg.refined == "searching" and pts and #pts >= 2 then
        local total = 0
        for k = 2, #pts do total = total + math.sqrt((pts[k].x - pts[k - 1].x) ^ 2 + (pts[k].y - pts[k - 1].y) ^ 2) end
        if total >= MIN_INSET_LEG then
            local a, ai = Along(pts, INSET, false)
            local b, bi = Along(pts, INSET, true)
            if a and b then
                leg.refined = "retry"
                local cont = leg.from.cont
                cancelSearch = Nav.Find(cont, { cont = cont, x = a.x, y = a.y }, { cont = cont, x = b.x, y = b.y },
                    state.plan.speed, function(path)
                        cancelSearch = nil
                        if state ~= mine then return end
                        if path then
                            local out = {}
                            for k = 1, ai - 1 do out[#out + 1] = pts[k] end
                            for _, p in ipairs(path.points) do out[#out + 1] = p end
                            for k = bi + 1, #pts do out[#out + 1] = pts[k] end
                            leg.refined = true
                            Replace(leg, i, out, path.secs + 2 * INSET * 1.3 / (state.plan.speed or 7))
                        else
                            Failed(leg, i, from, mine)
                        end
                        Refine()
                    end)
                return
            end
        end
    end
    leg.refined = "failed"
    local est = Pl.WalkEstimate(from, leg.to)
    if est and est.points and #est.points > 2 then Replace(leg, i, est.points, est.secs) end
end

Refine = function()
    StopSearch()
    local Nav = ns.TravelNav
    if not (state and Nav and Nav.Available()) then return end
    local legs = state.plan.legs
    for i = state.index, #legs do
        local leg = legs[i]
        if leg.kind == "walk" and not leg.refined and leg.from.cont == leg.to.cont and Nav.Has(leg.from.cont) then
            local from = leg.from
            local here = i == state.index and Pl.PlayerPoint()
            if here and here.cont == from.cont then from = here end
            local mine = state
            leg.refined = "searching"
            cancelSearch = Nav.Find(from.cont, { cont = from.cont, x = from.x, y = from.y, layer = from.layer, map = from.map },
                leg.to, state.plan.speed, function(path)
                    cancelSearch = nil
                    if state ~= mine then return end
                    if path then
                        leg.refined = true
                        Replace(leg, i, path.points, path.secs)
                    else
                        Failed(leg, i, from, mine)
                        if leg.refined == "retry" then return end
                    end
                    Refine()
                end)
            return
        end
    end
end

---------------------------------------------------------------------------
-- Start, cancel
---------------------------------------------------------------------------
local ticker = CreateFrame("Frame")
ticker:Hide()

function T.Cancel()
    StopSearch()
    if state and OurWaypoint() and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
    state, lastWaypoint, aimPending = nil, nil, false
    Save(nil)
    ticker:Hide()
    Changed()
end

local function Start(plan, goal)
    state = { plan = plan, index = 1, goal = goal }
    Save(goal)
    Aim()
    ticker:Show()
    Changed()
    Refine()
end

-- plan from you to `goal` and start; false and why when it can't
local function Plan(goal, quiet)
    local here = Pl.PlayerPoint()
    if not here then return false, "unknown" end
    if here.cont == goal.cont and G.Dist(here, goal) <= GOAL_REACH then return false, "here" end
    local plan = Pl.Find(here, goal)
    if not plan or #plan.legs == 0 then
        if not quiet then Say("no route there.") end
        return false, "no route"
    end
    Start(plan, goal)
    return true
end
function T.Go(goal)
    if not Valid(goal) then return false, "unknown" end
    return Plan(Copy(goal), false)
end

local function Arrived()
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.MAP_PING or 3175, "Master") end
    T.Cancel()
end

---------------------------------------------------------------------------
-- Following it, every second
---------------------------------------------------------------------------
local wait = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = TICK
    if not state then ticker:Hide() return end
    local legs = state.plan.legs
    -- (in flight: nothing till landing; the route flies over other steps)
    if UnitOnTaxi and UnitOnTaxi("player") then
        if not state.taxi then
            local leg = legs[state.index]
            if leg and leg.kind ~= "flight" and legs[state.index + 1] and legs[state.index + 1].kind == "flight" then
                state.index = state.index + 1
                state.progress, state.target, state.proj = nil, nil, nil
            end
            state.taxi = { start = GetTime() }
            Changed()
        end
        return
    elseif state.taxi then
        state.taxi = nil
        Changed()
    end
    local here = Pl.PlayerPoint()
    if not here then return end
    for j = #legs, state.index, -1 do
        local leg = legs[j]
        local reach = REACH[leg.kind] or REACH.walk
        if j == #legs and leg.kind == "walk" then reach = GOAL_REACH end
        if leg.to.cont == here.cont and G.Dist(here, leg.to) <= reach then
            if j == #legs then
                Arrived()
            else
                state.index = j + 1
                state.progress, state.target, state.proj, state.off = nil, nil, nil, 0
                Aim()
                Changed()
            end
            return
        end
    end
    FollowWalk(here)
    local p = state.proj
    -- (off the line a few seconds: planned again from where you are)
    if p and p.dist > OFF_ROUTE then
        state.off = (state.off or 0) + 1
        if state.off >= OFF_TICKS and GetTime() - lastReplan >= REPLAN_GAP then
            lastReplan = GetTime()
            StopSearch()
            Plan(state.goal, true)
        end
    else
        state.off = 0
    end
end)

---------------------------------------------------------------------------
-- Flight masters: the paths you've learned (when one's map opens) and the time of each direct flight
-- taken (FloatingMapDB.flightTimes, "from|to" by the flight masters' names), as OpenMap learns them
---------------------------------------------------------------------------
-- (a path the map lists as not learned (DISTANT, NONE) is marked false: a list carried over from
-- another character heals; a learned slot wins when several share a name, as in OpenMap)
local LEARNED = { CURRENT = true, REACHABLE = true, UNREACHABLE = true }
local taxi = {}
local function OnTaxiMap()
    if type(FloatingMapCharDB) ~= "table" or not NumTaxiNodes then return end
    FloatingMapCharDB.flightsKnown = FloatingMapCharDB.flightsKnown or {}
    taxi.here = nil
    local scanned = {}
    for i = 1, NumTaxiNodes() do
        local name, kind = TaxiNodeName(i), TaxiNodeGetType(i)
        if type(name) == "string" and name ~= "" then
            if LEARNED[kind] then
                scanned[name] = true
            elseif type(kind) == "string" and scanned[name] == nil then
                scanned[name] = false
            end
        end
        if kind == "CURRENT" then taxi.here = name end
    end
    for name, known in pairs(scanned) do FloatingMapCharDB.flightsKnown[name] = known end
end
-- The per-character save carries its character: a save from another one (copied over) loses its
-- flights and its route.
local function OwnSave()
    local ok, guid = pcall(UnitGUID, "player")
    if not ok or type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return end
    if FloatingMapCharDB.guid ~= nil and FloatingMapCharDB.guid ~= guid then
        FloatingMapCharDB.flightsKnown, FloatingMapCharDB.route = nil, nil
    end
    FloatingMapCharDB.guid = guid
end
if hooksecurefunc and TakeTaxiNode then
    hooksecurefunc("TakeTaxiNode", function(i)
        taxi.from, taxi.to, taxi.asked, taxi.flying = taxi.here, TaxiNodeName and TaxiNodeName(i), GetTime(), nil
        taxi.direct = GetNumRoutes and GetNumRoutes(i) == 1
    end)
end
local watcher = CreateFrame("Frame")
watcher:Hide()
watcher:SetScript("OnUpdate", function(self)
    if UnitOnTaxi("player") then
        taxi.flying = taxi.flying or GetTime()
    elseif taxi.flying then
        local secs = GetTime() - taxi.flying
        if taxi.from and taxi.to and taxi.direct and secs > 5 and type(FloatingMapDB) == "table" then
            FloatingMapDB.flightTimes = FloatingMapDB.flightTimes or {}
            FloatingMapDB.flightTimes[taxi.from .. "|" .. taxi.to] = math.floor(secs + 0.5)
        end
        wipe(taxi)
        self:Hide()
    elseif not taxi.asked or GetTime() - taxi.asked > 10 then
        wipe(taxi)
        self:Hide()
    end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(events.RegisterEvent, events, "TAXIMAP_OPENED")
pcall(events.RegisterEvent, events, "PLAYER_CONTROL_LOST")
pcall(events.RegisterEvent, events, "ZONE_CHANGED_NEW_AREA")
-- (after a /reload: the destination kept, planned again from where you are; you not found yet (a
-- dungeon, a slow load): kept, tried again at the next zone change)
local function Resume()
    if state or type(FloatingMapCharDB) ~= "table" then return end
    local saved = FloatingMapCharDB.route
    if not Valid(saved) then return end
    local ok, why = Plan(Copy(saved), true)
    if not ok and why ~= "unknown" then Save(nil) end
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        FloatingMapCharDB = type(FloatingMapCharDB) == "table" and FloatingMapCharDB or {}
        OwnSave()
        if Valid(FloatingMapCharDB.route) and C_Timer then C_Timer.After(RESUME_DELAY, Resume) end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        Resume()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if aimPending then Aim() end
    elseif event == "TAXIMAP_OPENED" then
        OnTaxiMap()
    elseif event == "PLAYER_CONTROL_LOST" then
        if taxi.asked then watcher:Show() end
    end
end)
