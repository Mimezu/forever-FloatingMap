-- FloatingMap's route to here (tests/Route.lua). Set on the card: a right-click, or R3 on the pad's
-- reticle; again on the destination clears it. Drawn on the card only.
-- Outdoors with OpenMap On Gamepad: its own route (its planner: the roads, your flight paths, boats,
-- zeppelins; its guide: the steps, the game's arrow), so one route in the game, the same on its map
-- and on the card. Without it: a straight line, and the game's waypoint for its arrow.
-- In a dungeon, on DungeonNav's plan: a straight line from you (no corridors are known), cleared
-- when you get there.
local _, ns = ...
local P = ns.P

local Rt = {}
ns.Route = Rt

-- the lines' colours, as OpenMap On Gamepad draws each kind of step
Rt.COLORS = {
    walk = { 0.95, 0.95, 0.95 }, flight = { 0.95, 0.78, 0.35 }, boat = { 0.30, 0.55, 0.95 },
    zeppelin = { 0.90, 0.25, 0.20 }, portal = { 0.70, 0.40, 0.95 }, tram = { 0.60, 0.68, 0.78 },
}
Rt.REACH = { world = 25, plan = 6 }  -- yd: there

local own                            -- our own route: { space, goal, waypoint }

local function Call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(f, ...)
    if ok then return a, b, c, d end
    return nil
end

-- OpenMap On Gamepad, its routes on (nil: not loaded, or its routes off)
function Rt.Engine()
    local o = rawget(_G, "OpenMapOnGamepad")
    local T = type(o) == "table" and o.Travel
    if not (type(T) == "table" and type(T.Go) == "function" and type(T.Live) == "function") then return nil end
    local opts = type(o.db) == "table" and o.db.options
    if not (type(opts) == "table" and opts.travel) then return nil end
    return o
end

-- the game's waypoint, set by us and still there
local function OurWaypoint()
    local w = own and own.waypoint
    if not (w and C_Map and C_Map.GetUserWaypoint) then return false end
    local p = Call(C_Map.GetUserWaypoint)
    if not (type(p) == "table" and p.uiMapID == w[1] and p.position) then return false end
    local x, y = Call(p.position.GetXY, p.position)
    return x ~= nil and math.abs(x - w[2]) < 0.001 and math.abs(y - w[3]) < 0.001
end
local function SetWaypoint(goal)
    if not (goal.map and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return nil end
    if C_Map.CanSetUserWaypointOnMap and not Call(C_Map.CanSetUserWaypointOnMap, goal.map) then return nil end
    local point = Call(UiMapPoint.CreateFromCoordinates, goal.map, goal.mx, goal.my)
    if not point then return nil end
    Call(C_Map.SetUserWaypoint, point)
    if C_Map.HasUserWaypoint and not Call(C_Map.HasUserWaypoint) then return nil end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then Call(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    return { goal.map, goal.mx, goal.my }
end
local function DropOwn()
    if OurWaypoint() and C_Map.ClearUserWaypoint then Call(C_Map.ClearUserWaypoint) end
    own = nil
end

-- A route to `goal`: { space = "world", cont, x, y (yards), map, mx, my (when on a map), name } or
-- { space = "plan", id (the instance), x, y (0..1 on DungeonNav's plan), name }. True: set.
function Rt.Go(goal)
    if not goal then return false end
    if goal.space == "world" then
        local o = Rt.Engine()
        if o then
            local g = { cont = goal.cont, x = goal.x, y = goal.y, map = goal.map, mx = goal.mx, my = goal.my, name = goal.name }
            local ok, started = pcall(o.Travel.Go, g)
            if ok and started then
                if own and own.space == "world" then DropOwn() end
                return true
            end
            return false
        end
    end
    if own then DropOwn() end
    own = { space = goal.space, goal = goal }
    if goal.space == "world" then own.waypoint = SetWaypoint(goal) end
    return true
end

-- the route drawn in this space (the map on the card; id: the dungeon shown): ours, else OpenMap On
-- Gamepad's outdoors
-- (one table, filled again each frame: nothing made per frame)
local cur = {}
function Rt.Current(space, id)
    if own and own.space == space and (space ~= "plan" or own.goal.id == id) then
        cur.plan, cur.legs, cur.index, cur.proj, cur.engine = nil, nil, nil, nil, nil
        cur.goal, cur.straight, cur.waypoint = own.goal, true, own.waypoint ~= nil
        return cur
    end
    if space ~= "world" then return nil end
    local o = Rt.Engine()
    if not (o and Call(o.Travel.Active)) then return nil end
    local plan, index, proj, goal = Call(o.Travel.Live)
    if not (type(plan) == "table" and type(plan.legs) == "table" and #plan.legs > 0) then return nil end
    cur.plan, cur.legs, cur.index, cur.proj, cur.engine = plan, plan.legs, index or 1, proj, o
    cur.goal, cur.straight, cur.waypoint = goal or plan.legs[#plan.legs].to, false, false
    return cur
end
-- the time left on OpenMap On Gamepad's route (s), nil on ours
function Rt.Remaining(c)
    if not (c and c.engine) then return nil end
    return Call(c.engine.Travel.Remaining)
end

-- a step's line in yards of its continent ({ { x = , y = }, ... }), as OpenMap On Gamepad draws it;
-- nil: a sea crossing
function Rt.Geometry(cur, leg)
    local R = cur.engine and cur.engine.TravelRoute
    if R and type(R.Geometry) == "function" then return Call(R.Geometry, leg) end
    if leg.from and leg.to and leg.from.cont == leg.to.cont then
        return { { x = leg.from.x, y = leg.from.y }, { x = leg.to.x, y = leg.to.y } }
    end
    return nil
end

-- cleared: ours in this space, else OpenMap On Gamepad's
function Rt.Clear(space)
    if own and own.space == space then DropOwn() return true end
    if space ~= "world" then return false end
    local o = Rt.Engine()
    if o and Call(o.Travel.Active) then Call(o.Travel.Cancel, true) return true end
    return false
end

-- each second: our own route, there (yd: how far now) -> cleared; its waypoint taken by another -> kept
-- without it
function Rt.Check(space, yd)
    if not (own and own.space == space and yd) then return end
    if yd <= Rt.REACH[space] then
        DropOwn()
        if PlaySound and SOUNDKIT and SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON then Call(PlaySound, SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON) end
    elseif own.waypoint and not OurWaypoint() then
        own.waypoint = nil
    end
end
function Rt.Own() return own end

-- yards between two points of DungeonNav's plan (0..1), from its world -> plan sum (w2p)
function Rt.PlanYards(map, ax, ay, bx, by)
    local t = map.w2p
    local k = math.sqrt(math.abs(t[1] * t[5] - t[2] * t[4]))
    if k == 0 then return nil end
    local dx, dy = (ax - bx) * map.w, (ay - by) * map.h
    return math.sqrt(dx * dx + dy * dy) / k
end
