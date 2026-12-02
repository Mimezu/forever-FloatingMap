-- lua5.1 tests/Route.lua (from the addon's folder): the route to here. Its sums; a right-click setting
-- one (our own: a straight line and the game's waypoint), on a mark its name, on the destination clearing
-- it; OpenMap On Gamepad's route drawn on the card, step by step, left to OpenMap's map when that draws
-- it; the pad: the left stick moving the reticle (the map sliding at an edge), the right one zooming
-- round it, R3 setting and clearing, the sticks given back in a fight; DungeonNav's plan: a straight
-- line, cleared when you get there. Mocks of the game, MimezuPad real.
local n = 0
local function check(ok, what) n = n + 1 assert(ok, what) end
local function near(a, b, what) check(a and b and math.abs(a - b) < 1e-6, what .. " (" .. tostring(a) .. " ~ " .. tostring(b) .. ")") end

---------------------------------------------------------------------------
-- The sums
---------------------------------------------------------------------------
local ns = {}
assert(loadfile("Pure.lua"))("FloatingMap", ns)
local P = ns.P
-- a zone as the game lays them: world x north (down the map: less), world y west (right: less)
local function World(u, v) return { 1000 - 3000 * v, 500 - 2000 * u } end
local f = P.Affine(World(0, 0), World(1, 0), World(0, 1))
local x, y = P.ToWorld(f, 0.25, 0.75)
near(x, World(0.25, 0.75)[1], "to the world x") near(y, World(0.25, 0.75)[2], "to the world y")
local u, v = P.ToMap(f, x, y)
near(u, 0.25, "back to the map u") near(v, 0.75, "back to the map v")
u, v = P.ToMap(f, World(1.5, -0.2)[1], World(1.5, -0.2)[2])
near(u, 1.5, "off the zone: past its edge u") near(v, -0.2, "v")
check(P.Affine(World(0, 0), World(0, 0), World(0, 1)) == nil, "no map there: nil")
-- the points of a line, thinned; its ends kept
local thin = P.Thin({ { 0, 0 }, { 0.5, 0 }, { 1, 0 }, { 3, 0 }, { 3.2, 0 } }, 2)
check(#thin == 3 and thin[2][1] == 3 and thin[3][1] == 3.2, "thinned to 2 px apart, the end kept")
-- the sticks: a rest, the reticle at a speed, held inside, the map sliding at an edge
check(select(1, P.Stick(0.1, 0.05)) == 0, "a stick at rest: nothing")
local rx, ry, sx, sy = P.Reticle(100, 100, 1, 0, 400, 0.1, 500, 300, 20)
check(rx == 140 and ry == 100 and sx == 0 and sy == 0, "the left stick right: 40 px at 400 px/s")
rx, ry = P.Reticle(100, 100, 0, 1, 400, 0.1, 500, 300, 20)
check(ry == 60, "the stick up: the reticle up the view")
rx, ry, sx = P.Reticle(470, 100, 1, 0, 400, 0.1, 500, 300, 20)
check(rx == 480 and sx == 40, "at the edge: held inside, the map slides the whole step")
-- a zoom round the reticle: the art point under it stays
local s0, l0, t0 = P.View(500, 300, 1000, 600, 2, 0.5, 0.5)
local s1 = s0 * 1.5
local cx, cy = P.ZoomAround(500, 300, 1000, 600, s0, l0, t0, s1, 100, 50)
local s2, l2, t2 = P.View(500, 300, 1000, 600, 3, cx, cy)
near(s2, s1, "zoomed")
near((100 - l2) / (1000 * s2), (100 - l0) / (1000 * s0), "the point under the reticle kept u")
near((50 - t2) / (600 * s2), (50 - t0) / (600 * s0), "and v")
check(P.Clock(200) == "3:20" and P.Clock(3900) == "1 h 05" and P.Yards(41.6) == "42 yd", "the words")

---------------------------------------------------------------------------
-- The game, mocked
---------------------------------------------------------------------------
local frames = {}
local Frame = {}
local function New(kind, name, parent)
    local fr = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, hooks = {},
        w = 100, h = 100, points = {}, alpha = 1, level = parent and (parent.level or 0) + 1 or 1, calls = {} }, Frame)
    frames[#frames + 1] = fr
    if name then _G[name] = fr end
    return fr
end
Frame.__index = function(_, k)
    local m = rawget(Frame, k)
    if m then return m end
    return function(self, ...) self.calls[k] = { ... } end
end
local function Fire(fr, name, ...)
    if fr.scripts[name] then fr.scripts[name](fr, ...) end
    for _, h in ipairs(fr.hooks[name] or {}) do h(fr, ...) end
end
function Frame:Show() if not self.shown then self.shown = true Fire(self, "OnShow") end end
function Frame:Hide() if self.shown then self.shown = false Fire(self, "OnHide") end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() local p = rawget(self, "parent") return self.shown and (p == nil or p:IsVisible()) end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:HookScript(name, fn) self.hooks[name] = self.hooks[name] or {} table.insert(self.hooks[name], fn) end
function Frame:GetParent() return rawget(self, "parent") end
function Frame:GetChildren() return unpack({}) end
function Frame:IsObjectType(t) return self.kind == t end
function Frame:IsMouseEnabled() return true end
function Frame:IsEnabled() return true end
function Frame:CreateTexture() return New("Texture", nil, self) end
function Frame:CreateLine() return New("Line", nil, self) end
function Frame:CreateFontString() local fs = New("FontString", nil, self) fs.SetText = function(s, t) s.text = t end return fs end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetSize() return self.w, self.h end
function Frame:SetPoint(...) table.insert(self.points, { ... }) end
function Frame:ClearAllPoints() self.points = {} end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha() return self.alpha end
function Frame:GetFrameLevel() return self.level end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetLeft() return 100 end
function Frame:GetTop() return 0 end
local mouseOn = false
function Frame:IsMouseOver() return mouseOn end
function Frame:SetTexture(t) self.texture = t end
function Frame:SetRotation(r) self.rotation = r end
function Frame:SetThickness(t) self.thick = t end
function Frame:SetStartPoint(_, _, x1, y1) self.x1, self.y1 = x1, -y1 end
function Frame:SetEndPoint(_, _, x2, y2) self.x2, self.y2 = x2, -y2 end
function Frame:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function Frame:SetVertexColor(r, g, b) self.vertex = { r, g, b } end
function Frame:DrawBlob() end
function Frame:DrawNone() end

_G.CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
_G.UIParent = New("Frame", "UIParent") UIParent.w, UIParent.h = 1920, 1080
_G.SlashCmdList = {}
_G.print = function() end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local cursor = { 0, 0 }                                     -- (a spot of the view: GetLeft 100, GetTop 0)
_G.GetCursorPosition = function() return 100 + cursor[1], -cursor[2] end
_G.IsMouseButtonDown = function() return false end
_G.IsPlayerMoving = function() return false end
_G.GetPlayerFacing = function() return 1.5 end
_G.GetCVarBool = function() return true end
_G.GetCVar = function(name) if name == "GamepadMapScrollSpeed" then return "400" end end
_G.UnitExists = function() return false end
_G.C_Texture = { GetAtlasInfo = function() return { width = 16, height = 16 } end }
local clock = 0
_G.GetTime = function() return clock end
_G.C_Timer = { After = function(_, fn) fn() end }
_G.C_GamePad = { GetActiveDeviceID = function() return 0 end }
local fighting = false
_G.InCombatLockdown = function() return fighting end

local zone = 1424
local you = { 0.5, 0.5 }
local function Pos(a, b) return { GetXY = function() return a, b end } end
_G.CreateVector2D = function(a, b) return { a, b } end
local waypoint
_G.C_Map = {
    GetBestMapForUnit = function() return zone end,
    GetMapInfo = function() return { name = "Hillsbrad Foothills", parentMapID = 1415 } end,
    GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end,
    GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end,
    GetPlayerMapPosition = function() return Pos(you[1], you[2]) end,
    GetWorldPosFromMapPos = function(_, p) local w = World(p[1], p[2]) return 0, Pos(w[1], w[2]) end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(p) waypoint = p end,
    HasUserWaypoint = function() return waypoint ~= nil end,
    GetUserWaypoint = function() return waypoint end,
    ClearUserWaypoint = function() waypoint = nil end,
}
_G.UiMapPoint = { CreateFromCoordinates = function(id, a, b) return { uiMapID = id, position = Pos(a, b) } end }
local tracked
_G.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) tracked = on end }
_G.C_QuestLog = { GetQuestsOnMap = function() return { { questID = 11, x = 0.4, y = 0.4 } } end, IsComplete = function() return false end,
    GetTitleForQuestID = function() return "Rats in the Cellar" end }
local instance
_G.IsInInstance = function() if instance then return true, "party" end return false, "none" end
_G.GetInstanceInfo = function() return "Stormwind Stockade", instance and "party" or "none", 1, "Normal", 5, 0, false, instance end

assert(loadfile("MimezuPad.lua"))("FloatingMap", ns)
assert(loadfile("Route.lua"))("FloatingMap", ns)
assert(loadfile("Card.lua"))("FloatingMap", ns)
local events
for _, fr in ipairs(frames) do if fr.scripts.OnEvent then events = fr end end
FloatingMapDB = {}
events.scripts.OnEvent(events, "ADDON_LOADED", "FloatingMap")
events.scripts.OnEvent(events, "PLAYER_LOGIN")
FloatingMap_Toggle()
local card = FloatingMapCard
local view
for _, fr in ipairs(frames) do if fr.calls.SetClipsChildren then view = fr end end
view.w, view.h = 501, 334
local function Tick(k) for _ = 1, k or 1 do clock = clock + 1 / 60 card.scripts.OnUpdate(card, 1 / 60) end end
local function Lines()
    local k = 0
    for _, fr in ipairs(frames) do if fr.kind == "Line" and fr.shown then k = k + 1 end end
    return k
end
local function RightClick(vx, vy)
    cursor[1], cursor[2], mouseOn = vx, vy, true
    Tick(1)                                                -- (the mouse over it first: what it points at named)
    view.scripts.OnMouseUp(view, "RightButton")
    mouseOn = false
end
-- the view at zoom 1 on a 501 x 334 box: the 1002 x 668 art at half its size, you in the middle
Tick(70)
check(FloatingMapAPI.Source() == "blizzard", "Blizzard's art")

---------------------------------------------------------------------------
-- Our own route (no OpenMap On Gamepad): a straight line from you, the game's waypoint
---------------------------------------------------------------------------
RightClick(375.75, 83.5)                                   -- (0.75, 0.25 of the zone)
Tick(2)
local own = ns.Route.Own()
check(own and own.space == "world", "a right-click: a route")
near(own.goal.x, World(0.75, 0.25)[1], "to that spot x") near(own.goal.y, World(0.75, 0.25)[2], "y")
check(waypoint and waypoint.uiMapID == 1424 and tracked == true, "the game's waypoint set and tracked")
check(Lines() == 2, "one line from you (an edge and a core): " .. Lines())
local core
for _, fr in ipairs(frames) do if fr.kind == "Line" and fr.shown and fr.color and fr.color[4] == 0.95 then core = fr end end
check(core and math.abs(core.x1 - 501) < 1e-6 and math.abs(core.y1 - 334) < 1e-6, "it starts at you (art px)")
check(math.abs(core.x2 - 751.5) < 1e-6 and math.abs(core.y2 - 167) < 1e-6, "and ends at the spot")
check(math.abs(core.thick - 1.8 / 0.5) < 1e-6, "as thick on the screen as at zoom 1 (art at half size)")
-- hovered: its name and the way left
Tick(60)
cursor[1], cursor[2], mouseOn = 375.75, 83.5, true
Tick(2)
mouseOn = false
local label
for _, fr in ipairs(frames) do if fr.kind == "FontString" and fr.shown and rawget(fr, "text") then label = label or (fr.text:find("yd") and fr.text) end end
check(label == "Destination  \194\183  " .. P.Yards(math.sqrt(750 ^ 2 + 500 ^ 2)), "hovered: its words: " .. tostring(label))
-- on the destination again: cleared, the waypoint too
RightClick(375.75, 83.5)
Tick(2)
check(ns.Route.Own() == nil and waypoint == nil and Lines() == 0, "a right-click on it: cleared, the waypoint gone")
-- on a mark: its spot and name
RightClick(203, 136)                                      -- (3 px off the quest at 0.4, 0.4: 200, 133.6)
Tick(2)
own = ns.Route.Own()
check(own and own.goal.name == "Rats in the Cellar", "on a quest: its name")
near(own.goal.x, World(0.4, 0.4)[1], "its very spot")
-- you get there: cleared
you[1], you[2] = 0.4, 0.4
Tick(70)
check(ns.Route.Own() == nil and Lines() == 0, "there: cleared")
you[1], you[2] = 0.5, 0.5

---------------------------------------------------------------------------
-- OpenMap On Gamepad's route: planned by it, drawn on the card step by step
---------------------------------------------------------------------------
local T = { went = {}, cancels = 0 }
local plan
function T.Go(goal) T.went[#T.went + 1] = goal
    plan = { legs = {
        { kind = "walk", from = { cont = 0, x = World(0.5, 0.5)[1], y = World(0.5, 0.5)[2] }, to = { cont = 0, x = World(0.6, 0.5)[1], y = World(0.6, 0.5)[2] },
          points = { { x = World(0.5, 0.5)[1], y = World(0.5, 0.5)[2] }, { x = World(0.55, 0.52)[1], y = World(0.55, 0.52)[2] }, { x = World(0.6, 0.5)[1], y = World(0.6, 0.5)[2] } } },
        { kind = "flight", from = { cont = 0, x = World(0.6, 0.5)[1], y = World(0.6, 0.5)[2] }, to = { cont = 0, x = goal.x, y = goal.y } },
    } }
    T.state = { plan = plan, index = 1, goal = { cont = 0, x = goal.x, y = goal.y, name = goal.name } }
    return true
end
function T.Active() return T.state ~= nil end
function T.Live() local s = T.state return s.plan, s.index, s.proj, s.goal end
function T.Cancel() T.cancels = T.cancels + 1 T.state = nil end
function T.Remaining() return 200 end
function T.GoalName() return "Destination in Hillsbrad" end
local shows = 0
_G.OpenMapOnGamepad = { db = { options = { travel = true } }, Travel = T,
    TravelRoute = { Geometry = function(leg) if leg.points then return leg.points end
        return { { x = leg.from.x, y = leg.from.y }, { x = leg.to.x, y = leg.to.y } } end,
        Show = function() shows = shows + 1 end } }
RightClick(450, 250)
Tick(2)
check(#T.went == 1 and ns.Route.Own() == nil, "with it: its route, none of ours")
check(waypoint == nil, "no waypoint of ours (its guide sets the game's)")
-- the walk: from you to its first point, then 2 stretches; the flight: 1 stretch; each an edge and a core
check(Lines() == 2 * 3 + 2, "its steps drawn: " .. Lines())
local stop, pin
for _, fr in ipairs(frames) do
    local look = rawget(fr, "look")
    if fr.kind == "Texture" and look and look.size == 9 and fr.shown then stop = fr end
    if fr.kind == "Texture" and look and look.size == 26 and fr.shown then pin = fr end
end
check(stop and stop.vertex[1] == 0.95 and stop.vertex[2] == 0.78, "a dot where the flight starts, in its gold")
check(pin and pin.vertex[1] == 1, "the destination's pin")
-- on the walk: the part behind you gone
T.state.proj = { j = 2, x = World(0.56, 0.515)[1], y = World(0.56, 0.515)[2], px = 0, py = 0 }
Tick(2)
check(Lines() == 2 * 2 + 2 * 1, "you along the walk: you to it, it to its end, the flight: " .. Lines())
-- the next step: the walk done
T.state.index, T.state.proj = 2, nil
Tick(2)
check(Lines() == 2, "on the flight: its line only: " .. Lines())
-- on the destination: cleared through it
local gx, gy = 0, 0
for _, fr in ipairs(frames) do if fr == pin then gx, gy = fr.points[1][4], -fr.points[1][5] end end
RightClick(gx, gy)
Tick(2)
check(T.cancels == 1 and Lines() == 0, "a right-click on its destination: cancelled")
-- OpenMap's map on the card drawing it itself: ours left out, its own kept up with you each second
local om = {}
_G.OpenMapAPI = om
function om.WorldFromMap(_, a, b) return 0.2 + 0.1 * a, 0.3 + 0.1 * b end
function om.WorldSize() return 10000, 6000 end
function om.IsLent() return om.lent end
function om.LendArt(fr) om.lent = true om.view = fr return 700 end
function om.LentView() end
function om.ReturnArt() om.lent = false end
function om.LentShows(kind) return kind == "omgp_journey" end
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")
RightClick(450, 250)
T.state.proj = { j = 1, x = 0, y = 0, px = 0, py = 0 }
Tick(130)
check(FloatingMapAPI.Source() == "openmap" and om.lent, "OpenMap's map on the card")
check(Lines() == 0 and shows > 0, "its route drawn by it, kept up: none of our lines")
FloatingMapAPI.SetSource("blizzard")
Tick(70)
check(Lines() > 0, "Blizzard's art: ours again")
T.Cancel()
_G.OpenMapOnGamepad = nil
_G.OpenMapAPI = nil
Tick(70)

---------------------------------------------------------------------------
-- The pad: the reticle on the left stick, the zoom on the right, R3 sets and clears
---------------------------------------------------------------------------
FloatingMap_Pad()
local pad = MimezuPad.Top()
check(pad and FloatingMapAPI.PadOn(), "the pad on the card")
Tick(2)
local reticle
for _, fr in ipairs(frames) do if fr.kind == "Frame" and fr.w == 38 and fr.shown then reticle = fr end end
check(reticle and reticle.points[1][4] == 250.5 and reticle.points[1][5] == -167, "the reticle in the middle")
local sticks
for _, fr in ipairs(frames) do if fr.scripts.OnGamePadStick then sticks = fr end end
check(sticks and sticks.calls.EnableGamePadStick[1] == true and sticks.calls.SetPropagateKeyboardInput[1] == false,
    "a frame of the pad's takes the sticks")
sticks.scripts.OnGamePadStick(sticks, "Left", 1, 0)
Tick(15)                                                  -- (a quarter second at 400 px/s)
check(math.abs(reticle.points[1][4] - 350.5) < 1, "the left stick: the reticle right: " .. reticle.points[1][4])
sticks.scripts.OnGamePadStick(sticks, "Left", 0, 0)
local zoom = FloatingMapDB.zoom
sticks.scripts.OnGamePadStick(sticks, "Right", 0, 1)
Tick(30)
sticks.scripts.OnGamePadStick(sticks, "Right", 0, 0)
check(FloatingMapDB.zoom > zoom, "the right stick up: zoomed in")
check(pad:Press("PADRSTICK"), "R3 taken")
Tick(2)
check(ns.Route.Own() ~= nil and Lines() == 2, "R3: a route to the reticle")
local legend
for _, item in ipairs(MimezuPad.LegendItems(pad:InUse(), pad.opts.words())) do if item.key == "PADRSTICK" then legend = item.word end end
check(legend == "Clear", "R3 in the legend: Clear, on its destination")
pad:Press("PADRSTICK")
Tick(2)
check(ns.Route.Own() == nil, "R3 on it again: cleared")
-- a fight: the sticks back to the game
events.scripts.OnEvent(events, "PLAYER_REGEN_DISABLED")
check(not sticks.shown and sticks.parent.shown, "a fight: the sticks given back, the pad frame still there")
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
check(sticks.shown, "after it: ours again")
FloatingMap_Pad()
Tick(2)
check(not reticle.shown, "the pad off: no reticle")

---------------------------------------------------------------------------
-- DungeonNav's plan: a straight line from you, cleared when you get there
---------------------------------------------------------------------------
_G.DungeonNavData = { [34] = {
    name = "Stormwind Stockade", w = 667, h = 531, q = 1, w2p = { 0, -2, 304.08, -2, 0, 394.6 }, cuts = { -13.1 },
    levels = { {} },
    groups = { { z = { -35.5, -26.2 }, box = { 158.5, 55.9, 43.2, 62.3 }, levels = { 1 }, tiles = { { 211720, 158.48, 55.87, 64, 64 } } } },
} }
local loc = { running = false }
_G.DungeonNavLocator = loc
function loc.IsRunning() return loc.running end
function loc.Start() loc.running = true return true end
function loc.Stop() loc.running = false end
function loc.Get() return unpack(loc.fix) end
loc.fix = { 153.85, 62.29, -30, 1.2, 0.1 }                -- (plan px 179.5, 86.4)
instance, zone = 34, nil
FloatingMapDB.sourceIn = "dungeonnav"
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(70)
check(FloatingMapAPI.Source() == "dungeonnav", "DungeonNav's plan")
RightClick(300, 200)
Tick(2)
own = ns.Route.Own()
check(own and own.space == "plan" and own.goal.id == 34, "a right-click: a route on the plan")
check(Lines() == 2, "a straight line from you")
-- you walk there: cleared at 6 yd
local gpx, gpy = own.goal.x * 667, own.goal.y * 531
loc.fix = { (394.6 - gpy) / 2 + 1, (304.08 - gpx) / 2, -30, 1.2, 0.1 }   -- (a yard off)
Tick(70)
check(ns.Route.Own() == nil and Lines() == 0, "there: cleared")
-- out of the dungeon: a plan route never drawn on the zone
RightClick(300, 200)
instance, zone = nil, 1424
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(70)
check(FloatingMapAPI.Source() ~= "dungeonnav" and Lines() == 0, "outside: the dungeon's line not on the zone")

io.write(("FloatingMap route: %d checks ok\n"):format(n))
