-- lua5.1 tests/OpenMapLend.lua (from FloatingMap's folder): OpenMapLend.lua, OpenMap's map lent to the card
-- with OpenMap as it ships, against a stand-in for what OpenMap shows other addons (_G.OpenMap: its art's
-- functions, MapStitch; its "worldmap" module; Safe). Refused, and why, without OpenMap or a part of it, or
-- while the world map is open; lent: laid out on the world, shown, levels lifted in order; the world map
-- opening takes it back as it was (its map laid out again, levels, shown). Kept up while lent: your arrow,
-- your group's dots and the quests, OpenMap's code asked to act as on its controller view only meanwhile.
local n = 0
local function check(ok, what) n = n + 1 assert(ok, what) end

local F = {}
F.__index = F
local function Frame(level, parent)
    local f = setmetatable({ level = level, parent = parent, children = {}, shown = true, hooks = {}, events = {} }, F)
    if parent then table.insert(parent.children, f) end
    return f
end
function F:GetFrameLevel() return self.level end
function F:SetFrameLevel(l) self.level = l end
function F:GetChildren() return unpack(self.children) end
function F:SetParent(p) self.parent = p self.level = (p and p.level or 0) + 1 end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:GetWidth() return self.w or 0 end
function F:GetHeight() return self.h or 0 end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:IsShown() return self.shown end
function F:IsVisible() return self.shown end
function F:SetScript(name, fn) self.scripts = self.scripts or {} self.scripts[name] = fn end
function F:SetScale(s) self.scale = s end
function F:ClearAllPoints() self.point = nil end
function F:SetPoint(...) self.point = { ... } end
function F:HookScript(name, fn) self.hooks[name] = fn end
function F:RegisterEvent(e) self.events[e] = true end
function F:Fire(name) if self.hooks[name] then self.hooks[name](self) end end

local frames = {}
CreateFrame = function() local f = Frame(1) frames[#frames + 1] = f return f end
local now = 0
GetTime = function() return now end
GetPlayerFacing = function() return 1.5 end

local ns = { OMLend = nil }
assert(loadfile("OpenMapLend.lua"))("FloatingMap", ns)
local L = ns.OMLend

-- no OpenMap: nothing lent, and why
check(L.Get() == nil and L.Why() == "OpenMap not loaded", "no OpenMap: not lent, and why")
local none, why = L.LendArt(Frame(50), 51)
check(none == nil and why == "OpenMap not loaded", "LendArt says so too")

-- the stitched art: a root with a child, the icons, the chart; on Blizzard's canvas, laid out for 1424
local blizzardCanvas = Frame(200)
local root = Frame(300, blizzardCanvas)
local rootChild = Frame(310, root)
local pinRoot = Frame(400, blizzardCanvas)
local chart = Frame(290, blizzardCanvas)
local host = 1424
local shownNow = false
local built = true
local S = { WORLD = 947, rehosted = false }
local rects = { [947] = { 0, 1, 0, 1 }, [1424] = { 0.2, 0.3, 0.4, 0.5 }, [1425] = { 0.3, 0.4, 0.3, 0.4 } }
function S.IsBuilt() return built end
function S.Size() return 10000, 6000 end
function S.Roots() return root, pinRoot, chart end
function S.Layout(id) host = id return true end
function S.Rehost(to)
    local dest = to or blizzardCanvas
    root:SetParent(dest) pinRoot:SetParent(dest) chart:SetParent(dest)
    S.rehosted = to and true or false
end
function S.SetShown(on) shownNow = on and true or false end
function S.IsShownNow() return shownNow end
function S.SetPlayer(u, v, facing) S.player = u and { u, v, facing } or nil end
function S.SetZoom(z, px) S.zoom, S.px = z, px end
function S.SetView(u, v) S.u, S.v = u, v end
function S.Rect(id) local r = rects[id] if r then return r[1], r[2], r[3], r[4] end end
local mod = { db = {}, OwnViewOn = function() return false end, PadViewOn = function() return false end }
function mod.HostMap() return 1424 end
function mod.IsStitched() return true end
local here = { 1424, 0.5, 0.5 }
local OM = { MapStitch = S, modules = { worldmap = mod } }
OM.Safe = {
    PlayerPos = function() return here[1], here[2], here[3] end,
    Call = function(fn, ...) if type(fn) == "function" then return fn(...) end end,
}
function OM:GetModule(key) return self.modules[key] end
_G.OpenMap = OM
WorldMapFrame = Frame(100)
WorldMapFrame.shown = false

-- an OpenMap without a part this needs: not lent, and which part
local layout = S.Layout
S.Layout = nil
check(L.Get() == nil and L.Why() == "this OpenMap has no MapStitch.Layout", "a part missing: named")
S.Layout = layout
check(L.Get() == L and L.Why() == nil, "OpenMap as it ships: lent from")

-- not built yet; with the Gamepad UI on, OpenMap's map off till its controller view opens
local view = Frame(50)
view.w, view.h = 500, 300
built = false
none, why = L.LendArt(view, 51)
check(none == nil and why == "not built yet", "not built yet")
mod.padWaits = true
none, why = L.LendArt(view, 51)
check(none == nil and why == "off in the Gamepad UI", "off in the Gamepad UI")
mod.padWaits, built = nil, true

-- refused while the world map is open, or OpenMap's own view is up
WorldMapFrame.shown = true
none, why = L.LendArt(view, 51)
check(none == nil and why == "the world map is open" and not L.IsLent(), "refused while the world map is open, and why")
WorldMapFrame.shown = false
mod.OwnViewOn = function() return true end
none, why = L.LendArt(view, 51)
check(none == nil and why == "the own view is up", "refused with OpenMap's own view up")
mod.OwnViewOn = function() return false end

-- lent
local refreshes = {}
mod.RefreshGroup = function()
    refreshes[#refreshes + 1] = { "group", mod.HostMap(), mod.IsStitched() }
end
function mod:RefreshQuests()
    assert(self == mod)
    refreshes[#refreshes + 1] = { "quests", mod.HostMap(), mod.IsStitched() }
end
mod.ToWorld = function(id, x, y) local l, r, t, b = S.Rect(id) return l + x * (r - l), t + y * (b - t) end
mod.IsStitched = function() return false end   -- (the Gamepad UI on: OpenMap's usual map off)
local top = L.LendArt(view, 51)
check(type(top) == "number" and L.IsLent(), "lent while it's closed")
check(host == S.WORLD and S.rehosted and root.parent.parent == view, "laid out on the whole world, on our canvas in the view")
check(shownNow and L.LentArrow(), "shown, your arrow OpenMap's own (kept up on the card)")
check(chart.level < root.level and root.level < rootChild.level and rootChild.level < pinRoot.level, "levels lifted in their order")
check(chart.level >= 52 and top == pinRoot.level, "over the borrower's level; the top returned")
check(L.LendArt(view, 51) == top, "lent once")
check(#refreshes == 2 and refreshes[1][1] == "group" and refreshes[2][1] == "quests", "just lent: the group's dots and the quests as they are now")
check(refreshes[1][2] == nil and refreshes[1][3] == true and refreshes[2][2] == nil and refreshes[2][3] == true,
    "OpenMap's code run as on its controller view: no Blizzard map underneath, its map on")
check(mod.HostMap() == 1424 and mod.IsStitched() == false, "and OpenMap's own functions put back right after")
mod.db.playerArrow = false
check(not L.LentArrow(), "Your arrow off in OpenMap: none of its")
mod.db.playerArrow = nil

-- kept up while seen: your arrow every frame, the group twice a second, the quests after a change
local canvas = root.parent
canvas.scripts.OnUpdate(canvas, 0.1)
check(S.player and math.abs(S.player[1] - 0.25) < 1e-9 and math.abs(S.player[2] - 0.45) < 1e-9 and S.player[3] == 1.5,
    "your arrow where you are on OpenMap's world")
check(#refreshes == 2, "the group not every frame")
canvas.scripts.OnUpdate(canvas, 0.5)
check(#refreshes == 3 and refreshes[3][1] == "group", "the group's dots twice a second")
local events
for _, f in ipairs(frames) do if f.events.QUEST_LOG_UPDATE then events = f end end
check(events ~= nil, "the quest log listened to")
events.scripts.OnEvent(events, "QUEST_LOG_UPDATE")
now = 1
canvas.scripts.OnUpdate(canvas, 0.6)
check(#refreshes == 4 and refreshes[4][1] == "group", "a quest change: not read again at once after the last reading")
now = 2.5
canvas.scripts.OnUpdate(canvas, 0.6)
check(#refreshes == 6 and refreshes[6][1] == "quests", "then read")
now = 5
canvas.scripts.OnUpdate(canvas, 0.6)
check(#refreshes == 7, "no change: the quests left as they are")
here[1] = nil
canvas.scripts.OnUpdate(canvas, 0.1)
check(S.player == nil, "you nowhere on its world: no arrow")
here[1] = 1424
mod.IsStitched = function() return true end

-- the view
L.LentView(0.3, 0.4, 0.05)
check(S.u == 0.3 and S.v == 0.4 and S.px == 0.05 and canvas.scale == 0.05, "OpenMap's view work at the borrower's view")

-- the world map opening takes it back: its own map from before
WorldMapFrame.shown = true
WorldMapFrame:Fire("OnShow")
check(not L.IsLent() and not S.rehosted and not canvas.shown, "taken back as the world map opens")
check(host == 1424, "laid out for its map again")
check(root.level == 300 and rootChild.level == 310 and pinRoot.level == 400 and chart.level == 290, "levels as they were")
check(shownNow == true, "the world map opening: shown left to OpenMap")
-- the borrower closing (the world map still closed): shown as it was
WorldMapFrame.shown = false
S.SetShown(false)
L.LendArt(view, 51)
L.ReturnArt()
check(shownNow == false and host == 1424, "the card closing: shown and laid out as before")

-- lent again, and the world map opening onto another map (OpenMap lays it out itself): left to it
L.LendArt(view, 51)
WorldMapFrame.shown = true
S.Layout(1425)                     -- (OpenMap's own, as the map opens onto Alterac)
shownNow = true
WorldMapFrame:Fire("OnShow")
check(host == 1425 and shownNow == true and not L.IsLent(), "OpenMap's own layout for the map it opened onto kept")
WorldMapFrame.shown = false

-- the controller view's art (gamepad mode): laid out on the world already, and so left
mod.PadViewOn = function() return true end
S.Layout(947)
L.LendArt(view, 51)
L.ReturnArt()
check(host == 947, "the controller view's art: on the world, as it was")
mod.PadViewOn = function() return false end
S.Layout(1424)

-- zones on OpenMap's world: by its API, else from the zone's rectangle there
local u, v = L.WorldFromMap(1424, 0.5, 0.5)
check(u and math.abs(u - 0.25) < 1e-9 and math.abs(v - 0.45) < 1e-9, "a zone placed on OpenMap's world")
OpenMapAPI = { WorldFromMap = function() return 0.7, 0.8 end }
u, v = L.WorldFromMap(1424, 0.5, 0.5)
check(u == 0.7 and v == 0.8, "OpenMap's own API asked first")
mod.ToWorld = nil
u, v = L.WorldFromMap(1424, 0.5, 0.5)
check(u and math.abs(u - 0.25) < 1e-9, "without OpenMap's usual map: from the rectangle")
check(L.WorldFromMap(9999, 0, 0) == nil, "a map not on its world: none")
OpenMapAPI = nil

-- a step failing while lending: everything put back, and why
S.Layout = function() error("boom") end
none, why = L.LendArt(view, 51)
S.Layout = layout
check(none == nil and why:find("boom") and not L.IsLent() and not S.rehosted and root.level == 300, "a failed lend undone, and why")

-- which of OpenMap's own icons are on its map (a set on, with pins)
local sets = { quests = { on = true, pins = { 1 } }, flight = { on = false, pins = { 1 } }, dungeons = { on = true, pins = {} },
    group = { on = true, shownNow = false, pins = { 1 } } }
function S.GetPinSet(k) return sets[k] end
check(L.LentShows("quests") and not L.LentShows("flight") and not L.LentShows("dungeons") and not L.LentShows("group")
    and not L.LentShows("nope"), "OpenMap's own icons: a set on, shown, with pins")

-- an error in OpenMap's code while kept up: its functions put back all the same
mod.RefreshGroup = function() error("group boom") end
mod.HostMap = function() return 1424 end
L.LendArt(view, 51)
check(L.IsLent() and mod.HostMap() == 1424 and mod.IsStitched() == true, "an error in OpenMap's code: its functions put back")
L.ReturnArt()
print(("OpenMap lending: %d checks ok"):format(n))
