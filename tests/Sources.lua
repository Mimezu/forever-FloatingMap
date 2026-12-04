-- lua5.1 tests/Sources.lua (from the addon's folder): where the map comes from. The circles shown
-- (none without an addon; Blizzard, OpenMap; in a dungeon DungeonMap and DungeonNav too), a click
-- switching, the fallback out of the dungeon (the dungeon choice kept), /fmap next, DungeonMap's
-- minimap lent and handed back, DungeonNav's plan drawn with you on it from its locator; pad mode
-- never taken by opening, taken by /fmap pad and given back by B; Focus UI putting the pad on the
-- card only when the game has nothing of its own to focus. Mocks of the game, MimezuPad real.
local n = 0
local function check(ok, what) n = n + 1 assert(ok, what) end

local frames = {}
local Frame = {}
local function New(kind, name, parent)
    local f = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, hooks = {},
        w = 100, h = 100, points = {}, alpha = 1, level = parent and (parent.level or 0) + 1 or 1, calls = {} }, Frame)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
Frame.__index = function(t, k)
    local m = rawget(Frame, k)
    if m then return m end
    return function(self, ...) self.calls[k] = { ... } end
end
local function Fire(f, name, ...)
    if f.scripts[name] then f.scripts[name](f, ...) end
    for _, h in ipairs(f.hooks[name] or {}) do h(f, ...) end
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
function Frame:IsMouseOver() return false end
function Frame:SetTexture(t) self.texture = t end
function Frame:SetRotation(r) self.rotation = r end
function Frame:DrawBlob() end
function Frame:DrawNone() end

_G.CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
_G.UIParent = New("Frame", "UIParent") UIParent.w, UIParent.h = 1920, 1080
_G.SlashCmdList = {}
_G.print = function() end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.GetCursorPosition = function() return 500, 500 end
_G.IsMouseButtonDown = function() return false end
_G.IsPlayerMoving = function() return false end
_G.GetPlayerFacing = function() return 1.5 end
_G.GetCVarBool = function() return true end
_G.UnitExists = function() return false end
_G.C_Texture = { GetAtlasInfo = function() return { width = 16, height = 16 } end }
local clock = 0
_G.GetTime = function() return clock end
_G.C_Timer = { After = function(_, fn) fn() end }
_G.C_GamePad = { GetActiveDeviceID = function() return 0 end }
local fighting = false
_G.InCombatLockdown = function() return fighting end
-- hooksecurefunc: the post-hook, as the game's
_G.hooksecurefunc = function(t, name, fn)
    local old = t[name]
    t[name] = function(...) old(...) fn(...) end
end

-- the game's map: one zone with art
local zone = 1424
local function Pos(x, y) return { GetXY = function() return x, y end } end
_G.C_Map = {
    GetBestMapForUnit = function() return zone end,
    GetMapInfo = function() return { name = "Hillsbrad Foothills", parentMapID = 1415 } end,
    GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end,
    GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end,
    GetPlayerMapPosition = function() return Pos(0.5, 0.5) end,
}
_G.C_QuestLog = { GetQuestsOnMap = function() return { { questID = 11, x = 0.4, y = 0.4 } } end, IsComplete = function() return false end }
-- the instance: none, or a dungeon (its id)
local instance
_G.IsInInstance = function() if instance then return true, "party" end return false, "none" end
_G.GetInstanceInfo = function() return "Stormwind Stockade", instance and "party" or "none", 1, "Normal", 5, 0, false, instance end

local function Tick(k) for _ = 1, k or 1 do clock = clock + 1 / 60 FloatingMapCard.scripts.OnUpdate(FloatingMapCard, 1 / 60) end end
local function Dot(key)
    for _, f in ipairs(frames) do if f.kind == "Button" and rawget(f, "key") == key and f.shown then return f end end
end
local function Row()
    local keys = {}
    for _, f in ipairs(frames) do if f.kind == "Button" and rawget(f, "key") and f.shown then keys[#keys + 1] = f.key end end
    return table.concat(keys, " ")
end
local function Shown(file)
    local k = 0
    for _, f in ipairs(frames) do if f.kind == "Texture" and rawget(f, "texture") == file and f.shown then k = k + 1 end end
    return k
end
local function Alpha(file)
    for _, f in ipairs(frames) do if f.kind == "Texture" and rawget(f, "texture") == file and f.shown then return f.alpha end end
end

local ns = {}
assert(loadfile("MimezuPad.lua"))("FloatingMap", ns)
assert(loadfile("Pure.lua"))("FloatingMap", ns)
assert(loadfile("Route.lua"))("FloatingMap", ns)
assert(loadfile("OpenMapLend.lua"))("FloatingMap", ns)
assert(loadfile("Card.lua"))("FloatingMap", ns)
local events
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f end end
FloatingMapDB = {}
events.scripts.OnEvent(events, "ADDON_LOADED", "FloatingMap")
events.scripts.OnEvent(events, "PLAYER_LOGIN")           -- (no GamepadMode yet: Focus UI not hooked, no error)

-- no map addon: no circles, Blizzard's art; opening never takes the pad
FloatingMap_Toggle()
local card = FloatingMapCard
Tick(3)
check(Row() == "" and Shown(1001) == 1, "no addon: no circles, the zone's art")
check(FloatingMapAPI.Source() == "blizzard", "Blizzard's map")
check(MimezuPad.Top() == nil and not FloatingMapAPI.PadOn(), "opened: the pad not taken")

-- an OpenMap without the parts its map is borrowed with (another version): Blizzard's art only, and
-- /fmap why names the part
_G.OpenMap = { MapStitch = {}, GetModule = function() return {} end }
_G.OpenMapAPI = { WorldFromMap = function(_, x, y) return 0.2 + 0.1 * x, 0.3 + 0.1 * y end }
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")
Tick(70)
local said
_G.print = function(s) said = s end
SlashCmdList.FLOATINGMAP("why")
_G.print = function() end
check(Row() == "" and FloatingMapAPI.Source() == "blizzard", "another OpenMap: Blizzard's art")
check(said and said:find("this OpenMap has no MapStitch.IsBuilt", 1, true), "/fmap why names the part: " .. tostring(said))
_G.OpenMap = nil

-- OpenMap with a lending of its own (OpenMapAPI.LendArt, should it ever have one; OpenMapLend.lua's tests
-- have ours): Blizzard, OpenMap; OpenMap's map wanted by default
local om = { shows = {} }
_G.OpenMapAPI = om
function om.WorldFromMap(_, x, y) return 0.2 + 0.1 * x, 0.3 + 0.1 * y end
function om.WorldSize() return 10000, 6000 end
function om.IsLent() return om.lent end
function om.LendArt(view, level) om.lent = true om.view = view return 700 end
function om.LentView() end
function om.ReturnArt() om.lent = false end
function om.LentShows() return false end
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")
Tick(70)
check(Row() == "blizzard openmap", "with OpenMap: Blizzard, OpenMap: " .. Row())
check(FloatingMapAPI.Source() == "openmap" and om.lent, "OpenMap's map on the card")
check(Shown(1001) == 0, "our art put away under it")

-- a dungeon: DungeonMap and DungeonNav too (DungeonNav only with a plan of this one)
local dm = {}
_G.DungeonMapAPI = dm
function dm.LendMinimap(frame, level) if dm.refuse then return nil, dm.refuse end dm.lent, dm.level = frame, level return true end
function dm.ReturnMinimap() dm.lent = nil dm.returned = (dm.returned or 0) + 1 end
function dm.IsLent() return dm.lent ~= nil end
function dm.Fit() dm.fits = (dm.fits or 0) + 1 end
function dm.Zoom(d) dm.zoomed = (dm.zoomed or 0) + d end
_G.DungeonNavData = { [34] = {
    name = "Stormwind Stockade", w = 667, h = 531, q = 1, w2p = { 0, -2, 304.08, -2, 0, 394.6 }, cuts = { -13.1 },
    levels = { {}, {} },
    groups = {
        { z = { -35.5, -26.2 }, box = { 158.5, 55.9, 43.2, 62.3 }, levels = { 1 }, tiles = { { 211720, 158.48, 55.87, 64, 64 } } },
        { z = { -35.2, -27.2 }, box = { 480.9, 149, 70.9, 70.9 }, levels = { 1 }, r = 21.5, tiles = { { 211710, 480.92, 148.96, 128, 128 } } },
        { z = { -13.1, 15.2 }, box = { 234.4, 274.6, 136.3, 136.3 }, levels = { 2 }, tiles = { { 211700, 234.37, 274.57, 256, 256 } } },
    },
} }
-- its bosses: one on level 1 with no model, one on level 2, a rare on level 1 with a model
_G.DungeonNavEncounters = { [34] = { list = {
    { name = "Targorr", x = 160, y = 60, levels = { 1 } },
    { name = "Bazil", display = 1621, x = 300, y = 330, levels = { 2 } },
    { name = "Bruegal", rare = true, display = 2142, x = 170, y = 70, levels = { 1 } },
    { name = "Nowhere" },
} } }
_G.SetPortraitTextureFromCreatureDisplayID = function(t, id) t:SetTexture("portrait:" .. id) end
local BOSS_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local loc = { running = false, starts = {}, stops = 0 }
_G.DungeonNavLocator = loc
function loc.IsRunning() return loc.running end
function loc.Start(id) loc.running = true loc.starts[#loc.starts + 1] = id return true end
function loc.Stop() loc.running = false loc.stops = loc.stops + 1 end
function loc.Get() if loc.fix then return unpack(loc.fix) end end

instance = 99                                             -- (a dungeon DungeonNav has no plan of)
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(3)
check(Row() == "blizzard openmap dungeonmap", "a dungeon without a plan: no DungeonNav circle: " .. Row())
check(FloatingMapAPI.Source() == "blizzard" and not om.lent, "inside: Blizzard by default, OpenMap's map handed back")
instance = 34
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(3)
check(Row() == "blizzard openmap dungeonmap dungeonnav", "the Stockade: all four: " .. Row())

-- DungeonMap's circle: its minimap lent into the view, our marks off, the wheel zooms it
Dot("dungeonmap").scripts.OnClick(Dot("dungeonmap"))
Tick(3)
check(FloatingMapAPI.Source() == "dungeonmap" and FloatingMapDB.sourceIn == "dungeonmap", "DungeonMap picked, kept for dungeons")
check(dm.lent ~= nil and dm.lent == om.view, "the minimap lent into the card's view")
check(Shown(1001) == 0, "no art of ours under it")
local view = om.view
view.scripts.OnMouseWheel(view, 1)
check(dm.zoomed == 1, "the wheel zooms the minimap")
-- the pad on it: the right stick zooms it too, in notches
FloatingMap_Pad()
local sticks
for _, fr in ipairs(frames) do if fr.scripts.OnGamePadStick then sticks = fr end end
sticks.scripts.OnGamePadStick(sticks, "Right", 0, 1)
Tick(40)
check(FloatingMapAPI.PadOn() and dm.zoomed == 3, "the pad's right stick zooms the minimap: " .. dm.zoomed)
sticks.scripts.OnGamePadStick(sticks, "Right", 0, 0)
FloatingMap_Pad()
dm.zoomed = 1
view.w = 300
Tick(2)
check(dm.fits == 1, "the view sized: the minimap fitted again")
-- its M map opening takes it back; the card asks again when it's free
dm.lent = nil
Tick(2)
check(dm.lent == nil, "taken back: not held")
Tick(20)
check(dm.lent ~= nil, "free again: borrowed back")

-- DungeonNav's circle: the plan drawn, the locator started, you on it from its fix, your level's rooms full
Dot("dungeonnav").scripts.OnClick(Dot("dungeonnav"))
Tick(3)
view.w, view.h = 700, 560                                 -- (room for the whole plan)
Tick(2)
check(FloatingMapAPI.Source() == "dungeonnav" and dm.lent == nil and dm.returned == 1, "DungeonNav picked: the minimap handed back")
check(loc.running and loc.starts[1] == 34, "the locator started for the Stockade")
check(Shown(211720) == 1 and Shown(211710) == 1 and Shown(211700) == 1, "the plan's rooms drawn")
check(Alpha(211700) == 1, "no fix yet: every level full")
local arrow
for _, f in ipairs(frames) do if f.calls.SetAtlas and f.calls.SetAtlas[1] == "UI-WorldMapArrow" then arrow = f end end
check(arrow and not arrow.shown, "no fix: you not placed")
check(Shown(BOSS_ICON) == 1 and Shown("portrait:1621") == 1 and Shown("portrait:2142") == 1,
    "no level known: every boss with a place, a portrait where it has a model")
loc.fix = { 153.85, 62.29, -30, 1.2, 0.1 }             -- (in the first room, level 1)
Tick(40)
check(arrow.shown, "a fix: you on the plan")
-- a tooltip or the loot up: the locator paused (its pin switches make tooltips blink), going again
-- 0.75 s after the last one went
local tipShown, stopsBefore = true, loc.stops
_G.GameTooltip = { IsShown = function() return tipShown end }
Tick(1)
check(not loc.running and loc.stops == stopsBefore + 1, "a tooltip: the locator paused")
Tick(120)
check(not loc.running, "still paused while the tooltip shows")
tipShown = false
Tick(30)
check(not loc.running, "half a second after: still paused")
Tick(30)
check(loc.running and loc.starts[#loc.starts] == 34, "the tooltip gone: going again")
_G.LootFrame = { IsShown = function() return true end }
Tick(1)
check(not loc.running, "the loot up: paused too")
_G.LootFrame, _G.GameTooltip = nil, nil
Tick(60)
check(loc.running, "the loot closed: going again")
check(Alpha(211720) == 1 and Alpha(211700) < 1, "level 1: its rooms full, the floor above dim")
check(Shown(BOSS_ICON) == 1 and Shown("portrait:2142") == 1 and Shown("portrait:1621") == 0, "level 1: its bosses only")
local quests = 0
for _, f in ipairs(frames) do local look = rawget(f, "look") if f.kind == "Texture" and look and look.sub == 5 and f.shown then quests = quests + 1 end end
check(quests == 0, "none of our own quest marks on the plan")

-- out of the dungeon: back to the outdoor choice (OpenMap), the locator stopped, the dungeon choice kept
instance = nil
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(3)
check(FloatingMapAPI.Source() == "openmap" and om.lent, "outside: OpenMap's map again")
check(not loc.running and loc.stops == stopsBefore + 3, "the locator stopped")
check(FloatingMapDB.sourceIn == "dungeonnav" and Row() == "blizzard openmap", "the dungeon choice kept; two circles again")
check(Shown(211720) == 0, "the plan put away")
check(Shown(BOSS_ICON) == 0 and Shown("portrait:2142") == 0, "its bosses too")
instance = 34
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(3)
check(FloatingMapAPI.Source() == "dungeonnav" and loc.running, "back in: DungeonNav again, as chosen")

-- a dungeon the game has no map of (Razorfen Downs: its M map shows the world): no Blizzard or OpenMap
-- circle, the arrow turned by the locator's heading (no facing from the game in there)
zone = nil
_G.GetPlayerFacing = function() return nil end
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(3)
check(Row() == "dungeonmap dungeonnav", "no map of the game's here: no Blizzard or OpenMap circle: " .. Row())
check(FloatingMapAPI.Source() == "dungeonnav", "DungeonNav kept")
loc.fix = { 153.85, 62.29, -30, 0.7, 0.1 }
Tick(40)
check(arrow.shown and arrow.rotation == 0.7, "the arrow turned by the locator's heading")
FloatingMapDB.sourceIn = "blizzard"
Tick(70)
check(FloatingMapAPI.Source() == "dungeonmap", "Blizzard chosen, but no map of it here: the first that can draw")
_G.DungeonMapAPI = nil
Tick(70)
check(Row() == "" and FloatingMapAPI.Source() == "dungeonnav", "DungeonNav alone: no circles, its plan")
check(FloatingMapDB.sourceIn == "blizzard", "the choice itself kept")
_G.DungeonMapAPI = dm
FloatingMapDB.sourceIn = "dungeonnav"
zone = 1424
_G.GetPlayerFacing = function() return 1.5 end
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(70)
check(FloatingMapAPI.Source() == "dungeonnav" and Row() == "blizzard openmap dungeonmap dungeonnav", "the Stockade again")

-- /fmap next steps the circles round
SlashCmdList.FLOATINGMAP("next")
Tick(2)
check(FloatingMapAPI.Source() == "blizzard" and FloatingMapDB.sourceIn == "blizzard", "/fmap next: round to Blizzard")
SlashCmdList.FLOATINGMAP("next")
Tick(2)
check(FloatingMapAPI.Source() == "openmap", "/fmap next: OpenMap")
FloatingMap_Next()
Tick(2)
check(FloatingMapAPI.Source() == "dungeonmap", "the binding: DungeonMap")
-- the locator: DungeonNav's own window keeps it when the card lets go
FloatingMapAPI.SetSource("dungeonnav")
Tick(2)
local theirs = New("Frame", "DungeonNavFrame")
FloatingMapAPI.SetSource("blizzard")
Tick(2)
check(loc.running, "DungeonNav's window open: its locator left running")
theirs.shown = false
FloatingMapAPI.SetSource("dungeonnav") Tick(2)
FloatingMapAPI.SetSource("blizzard") Tick(2)
check(not loc.running, "its window closed: the locator stopped with the plan")

-- pad mode: never by opening; /fmap pad takes it, B gives it back, L1 steps the map
FloatingMap_Toggle() FloatingMap_Toggle()
Tick(2)
check(MimezuPad.Top() == nil and not FloatingMapAPI.PadOn(), "opened again: the pad not taken")
SlashCmdList.FLOATINGMAP("pad")
local pad = MimezuPad.Top()
check(pad ~= nil and FloatingMapAPI.PadOn(), "/fmap pad: the card has the pad")
check(pad.window.parent == card and pad.window:IsVisible(), "on a frame of the card's")
check(pad:Press("PADLSHOULDER") and FloatingMapAPI.Source() ~= "blizzard", "L1: the map stepped")
check(pad:Press("PAD2") and not FloatingMapAPI.PadOn() and MimezuPad.Top() == nil, "B: the pad given back, the card open")
check(card:IsShown(), "the card stays open")
FloatingMap_Pad()
check(FloatingMapAPI.PadOn(), "the binding: on")
FloatingMap_Pad()
check(not FloatingMapAPI.PadOn(), "again: off")
-- closing the card gives the pad back too
FloatingMap_Pad()
FloatingMap_Toggle()
check(not FloatingMapAPI.PadOn() and MimezuPad.Top() == nil, "the card closed: the pad let go")
FloatingMap_Toggle()
-- in a fight the pad isn't taken (the library's rule)
fighting = true
FloatingMap_Pad()
check(FloatingMapAPI.PadOn() and not pad:HasPad(), "a fight: on, but the pad stays the game's")
fighting = false
FloatingMap_Pad()

-- Focus UI: the gamepad focus manager's toggle, as Blizzard's (hooked once it exists)
local cleared = 0
_G.UIErrorsFrame = { Clear = function() cleared = cleared + 1 end, AddExternalErrorMessage = function() end }
local fcm = { isUIFocused = false, shownFrames = {} }
function fcm:SetUIFocusState(on)
    if on then
        if self.isUIFocused then return end
        if #self.shownFrames == 0 then UIErrorsFrame:AddExternalErrorMessage("No interface frame to focus!") return end
        self.isUIFocused, self.focusedFrame = true, self.shownFrames[1]
    else
        self.isUIFocused, self.focusedFrame = false, nil
    end
end
function fcm:ToggleUIFocus() self:SetUIFocusState(not self.isUIFocused) end
function fcm:FrameShown(frame) table.insert(self.shownFrames, frame) self.isUIFocused, self.focusedFrame = true, frame end
_G.GamepadMode = { FrameControlsManager = fcm }
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(2)
check(not FloatingMapAPI.PadOn(), "nothing yet")
fcm:ToggleUIFocus()                                        -- (the card open, nothing of the game's to focus)
check(FloatingMapAPI.PadOn() and cleared == 1, "Focus UI with only the card: the pad on it, the game's message cleared")
fcm:ToggleUIFocus()
check(not FloatingMapAPI.PadOn() and cleared == 2, "Focus UI again: given back")
-- a window of the game's open: Focus UI focuses it, the card doesn't steal; our pad lets go
local panel = New("Frame", "SomeBlizzardPanel")
fcm.shownFrames = { panel }
fcm:ToggleUIFocus()
check(fcm.isUIFocused and not FloatingMapAPI.PadOn(), "a game window focused: the card untouched")
fcm:ToggleUIFocus()                                        -- (the game lets go of its window)
check(not fcm.isUIFocused and not FloatingMapAPI.PadOn(), "the game unfocused its window: the card doesn't take the pad")
fcm.shownFrames = {}
FloatingMap_Pad()
fcm:FrameShown(panel)                                      -- (a window opening focused, with the pad on the card)
check(fcm.isUIFocused and not FloatingMapAPI.PadOn(), "a window of the game's opened focused: ours let go")
fcm.isUIFocused, fcm.focusedFrame, fcm.shownFrames = false, nil, {}
-- in a fight: nothing
fighting = true
fcm:ToggleUIFocus()
check(not FloatingMapAPI.PadOn(), "a fight: Focus UI leaves the card alone")
fighting = false
-- the card closed: nothing (the game's message stays)
FloatingMap_Toggle()
cleared = 0
fcm:ToggleUIFocus()
check(not FloatingMapAPI.PadOn() and cleared == 0, "the card closed: nothing, the game's message stays")

-- A dungeon the game has no map of but has Blizzard's art of (Razorfen Downs): the Blizzard circle
-- draws its floors, on the floor of the sub-zone you're in; OpenMap's circle its own dungeon map (a
-- drawn one here), nothing lent; the title the dungeon's name
local function Floor(base) local t = {} for k = 1, 12 do t[k] = base + k end return t end
ns.DungeonArt = { [129] = { { tiles = Floor(5000), name = "Upper Halls" }, { tiles = Floor(5100), name = "The Bone Pile" } } }
_G.OpenMap = { MapDungeonDrawn = { [129] = { { tiles = Floor(6000), credit = "Someone" } } } }
local sub = "The Bone Pile"
_G.GetSubZoneText = function() return sub end
_G.GetMinimapZoneText = function() return "" end
_G.GetInstanceInfo = function()
    if instance == 129 then return "Razorfen Downs", "party", 1, "Normal", 5, 0, false, 129 end
    return "Stormwind Stockade", instance and "party" or "none", 1, "Normal", 5, 0, false, instance
end
local function Tile(file)
    for _, f in ipairs(frames) do if f.kind == "Texture" and rawget(f, "texture") == file and f.shown then return f end end
end
FloatingMap_Toggle()
om.lent = nil
instance, zone = 129, nil
FloatingMapDB.sourceIn = "blizzard"
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(70)
check(Row() == "blizzard openmap dungeonmap", "Razorfen Downs: Blizzard and OpenMap circles back: " .. Row())
check(FloatingMapAPI.Source() == "blizzard", "Blizzard's map, as chosen")
check(Shown(5101) == 1 and Shown(5001) == 0, "its art, on the floor of the sub-zone you're in")
local t4, t12 = Tile(5104), Tile(5112)
check(t4 and t4.calls.SetTexCoord[2] == 234 / 256 and t4.calls.SetTexCoord[4] == 1, "the right column's tiles cut to the picture")
check(t12 and t12.calls.SetTexCoord[4] == 156 / 256, "the bottom row's too")
check(card.title.text == "Razorfen Downs", "the title: the dungeon's name")
-- the circle on the card again: its next floor; kept while the sub-zone stays
Dot("blizzard").scripts.OnClick(Dot("blizzard"))
Tick(70)
check(FloatingMapAPI.Source() == "blizzard" and Shown(5001) == 1 and Shown(5101) == 0, "a click on it again: the next floor")
events.scripts.OnEvent(events, "ZONE_CHANGED_INDOORS")
Tick(70)
check(Shown(5001) == 1, "the same sub-zone: the floor picked stays")
sub = "Upper Halls"
events.scripts.OnEvent(events, "ZONE_CHANGED_INDOORS") Tick(70)
sub = "The Bone Pile"
events.scripts.OnEvent(events, "ZONE_CHANGED_INDOORS") Tick(70)
check(Shown(5101) == 1 and Shown(5001) == 0, "into another floor's sub-zone: its floor")
-- OpenMap's circle: its drawn map of the dungeon, OpenMap's world map not lent
Dot("openmap").scripts.OnClick(Dot("openmap"))
Tick(70)
check(FloatingMapAPI.Source() == "openmap" and Shown(6001) == 1 and Shown(5101) == 0, "OpenMap: its dungeon map")
check(not om.lent, "nothing of OpenMap's lent in here")
check(card.title.text == "Razorfen Downs", "the title still the dungeon's")
-- out again: the zone's art, its tiles whole, its name
instance, zone = nil, 1424
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
Tick(70)
check(Shown(6001) == 0 and Shown(5101) == 0, "outside: the dungeon's map put away")
check(card.title.text == "Hillsbrad Foothills", "the zone's name again")
FloatingMapAPI.SetSource("blizzard")
Tick(70)
local z4 = Tile(1004)
check(z4 and z4.calls.SetTexCoord[2] == 1 and z4.calls.SetTexCoord[4] == 1, "the zone's tiles whole again")

io.write(("FloatingMap sources: %d checks ok\n"):format(n))
