-- lua5.1 tests/OpenMapLend.lua (from FloatingMap's folder): OpenMap's local lending hook (its API.lua:
-- LendArt / LentView / ReturnArt) against a stand-in for its art. Refused while the world map is open;
-- lent: laid out on the world, shown, its own arrow off, levels lifted in order; the world map opening
-- takes it back as it was (its map laid out again, levels, shown, arrow).
-- (a sibling addon: next to this one, else in the live game folder, for a worktree elsewhere)
local function Sibling(rel)
    local f = io.open("../" .. rel, "rb")
    if f then f:close() return "../" .. rel end
    return "C:/games/World of Warcraft/_forever_/Interface/AddOns/" .. rel
end
local path = arg[1] or Sibling("OpenMap/API.lua")
local n = 0
local function check(ok, what) n = n + 1 assert(ok, what) end

local F = {}
F.__index = F
local function Frame(level, parent)
    local f = setmetatable({ level = level, parent = parent, children = {}, shown = true, hooks = {} }, F)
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
function F:Fire(name) if self.hooks[name] then self.hooks[name](self) end end

CreateFrame = function() return Frame(1) end
C_Timer = { After = function() end }
GetTime = function() return 0 end

-- the stitched art: a root with a child, the icons, the chart; on Blizzard's canvas, laid out for 1424
local blizzardCanvas = Frame(200)
local root = Frame(300, blizzardCanvas)
local rootChild = Frame(310, root)
local pinRoot = Frame(400, blizzardCanvas)
local chart = Frame(290, blizzardCanvas)
local host = 1424
local shownNow, playerHidden = false, false
local S = { WORLD = 947, rehosted = false }
local calls = {}
function S.IsBuilt() return true end
function S.Size() return 10000, 6000 end
function S.Roots() return root, pinRoot, chart end
function S.HostMapID() return host end
function S.Layout(id) host = id calls[#calls + 1] = "layout " .. id return true end
function S.Rehost(to)
    local dest = to or blizzardCanvas
    root:SetParent(dest) pinRoot:SetParent(dest) chart:SetParent(dest)
    S.rehosted = to and true or false
end
function S.SetShown(on) shownNow = on and true or false end
function S.IsShownNow() return shownNow end
function S.PlayerHidden() return playerHidden end
function S.SetPlayerHidden(h) playerHidden = h and true or false end
function S.SetPlayer(u, v, facing) S.player = u and { u, v, facing } or nil end
function S.SetZoom(z, px) S.zoom, S.px = z, px end
function S.SetView(u, v) S.u, S.v = u, v end
local mod = { OwnViewOn = function() return false end, PadViewOn = function() return true end }   -- (gamepad mode: the controller view's art)
local ns = { MapStitch = S, Safe = { Finite = function(...) for _, x in ipairs({ ... }) do if x ~= x or x == math.huge then return false end end return true end } }
function ns:GetModule() return mod end
WorldMapFrame = Frame(100)
WorldMapFrame.shown = false

assert(loadfile(path))("OpenMap", ns)
local API = OpenMapAPI

-- refused while the world map is open
WorldMapFrame.shown = true
local view = Frame(50)
view.w, view.h = 500, 300
local none, why = API.LendArt(view, 51)
check(none == nil and why == "the world map is open" and not API.IsLent(), "refused while the world map is open, and why")
WorldMapFrame.shown = false

-- lent
local top = API.LendArt(view, 51)
check(type(top) == "number" and API.IsLent(), "lent while it's closed, the controller view's art too")
check(host == S.WORLD and S.rehosted, "laid out on the whole world, on the borrower's canvas")
check(shownNow and not playerHidden and API.LentArrow(), "shown, your arrow OpenMap's own (kept up on the card)")
check(chart.level < root.level and root.level < rootChild.level and rootChild.level < pinRoot.level, "levels lifted in their order")
check(chart.level >= 52 and top == pinRoot.level, "over the borrower's level; the top returned")
check(API.LendArt(view, 51) == top, "lent once")

-- the view
API.LentView(0.3, 0.4, 0.05)
check(S.u == 0.3 and S.v == 0.4 and S.px == 0.05, "OpenMap's view work at the borrower's view")

-- the world map opening takes it back: its own map from before
WorldMapFrame.shown = true
WorldMapFrame:Fire("OnShow")
check(not API.IsLent() and not S.rehosted, "taken back as the world map opens")
check(host == 1424, "laid out for its map again")
check(root.level == 300 and rootChild.level == 310 and pinRoot.level == 400 and chart.level == 290, "levels as they were")
check(shownNow == true and playerHidden == false, "the world map opening: shown left to OpenMap, its arrow as it was")
-- the borrower closing (the world map still closed): shown as it was
WorldMapFrame.shown = false
S.SetShown(false)
API.LendArt(view, 51)
API.ReturnArt()
check(shownNow == false and host == 1424, "the card closing: shown and laid out as before")
WorldMapFrame.shown = true

-- lent again, and the world map opening onto another map (OpenMap lays it out itself): left to it
WorldMapFrame.shown = false
API.LendArt(view, 51)
WorldMapFrame.shown = true
S.Layout(1425)                     -- (OpenMap's own, as the map opens onto Alterac)
shownNow = true
WorldMapFrame:Fire("OnShow")
check(host == 1425 and shownNow == true, "OpenMap's own layout for the map it opened onto kept")


-- gamepad mode: OpenMap's usual map never set up (no mod.ToWorld); zones still placed on its world
function S.Rect(id) if id == 1424 then return 0.2, 0.3, 0.4, 0.5 end end
mod.ToWorld = nil
local u, v = API.WorldFromMap(1424, 0.5, 0.5)
check(u and math.abs(u - 0.25) < 1e-9 and math.abs(v - 0.45) < 1e-9, "a zone placed without OpenMap's usual map")
-- a step failing while lending: everything put back, and why
WorldMapFrame.shown = false
API.ReturnArt()
host = 1424
local layout = S.Layout
S.Layout = function() error("boom") end
local none, why = API.LendArt(view, 51)
S.Layout = layout
check(none == nil and why:find("boom") and not API.IsLent() and not S.rehosted, "a failed lend undone, and why")

-- which of OpenMap's own icons are on its map (a set on, with pins)
local sets = { quests = { on = true, pins = { 1 } }, flight = { on = false, pins = { 1 } }, dungeons = { on = true, pins = {} } }
function S.GetPinSet(k) return sets[k] end
check(API.LentShows("quests") and not API.LentShows("flight") and not API.LentShows("dungeons") and not API.LentShows("nope"),
    "OpenMap's own icons: a set on, with pins")

-- OpenMap's group dots and quests kept up while lent and seen (they're kept up only with the world map open)
local groupRefreshes, catchUps = 0, {}
mod.RefreshGroup = function() groupRefreshes = groupRefreshes + 1 end
mod.QuestsCatchUp = function(stale) catchUps[#catchUps + 1] = stale or false end
WorldMapFrame.shown = false
check(not mod.ArtLent() and not mod.LentSeen(), "not lent: OpenMap's own files told so")
API.LendArt(view, 51)
check(mod.ArtLent() and mod.LentSeen(), "lent and seen: OpenMap's own files told so")
check(groupRefreshes == 1 and catchUps[1] == true, "just lent: the group's dots and the quests as they are now")
local canvas = root.parent                -- (OpenMap's canvas in the view: its art moved onto it)
canvas.scripts.OnUpdate(canvas, 0.6)
check(groupRefreshes == 2 and catchUps[2] == false, "then kept up while it's seen")
canvas.scripts.OnUpdate(canvas, 0.1)
check(groupRefreshes == 2, "twice a second, not every frame")
API.ReturnArt()
check(not mod.ArtLent() and not mod.LentSeen(), "taken back: not lent")
print(("OpenMap lending: %d checks ok"):format(n))
