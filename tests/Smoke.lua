-- lua5.1 tests/Smoke.lua (from the addon's folder): Card.lua against mock map data: the card opens
-- with the zone's art, explored parts, quests and you; the lines; open / close; and Blizzard's map,
-- its settings and its panel code never touched
local frames = {}
local Frame = {}
local function New(kind, name, parent)
    local f = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {},
        w = 100, h = 100, points = {}, alpha = 1, level = parent and (parent.level or 0) + 1 or 1, scale = 1,
        calls = {} }, Frame)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
Frame.__index = function(t, k)
    local m = rawget(Frame, k)
    if m then return m end
    return function(self, ...) self.calls[k] = { ... } end
end
function Frame:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function Frame:Hide() if self.shown then self.shown = false if self.scripts.OnHide then self.scripts.OnHide(self) end end end
function Frame:IsShown() return self.shown end
function Frame:SetScript(n, fn) self.scripts[n] = fn end
function Frame:CreateTexture() return New("Texture", nil, self) end
function Frame:CreateFontString() local fs = New("FontString", nil, self) fs.SetText = function(s, t) s.text = t end return fs end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:SetHeight(h) self.h = h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:SetPoint(...) table.insert(self.points, { ... }) end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetPoint(i) local p = self.points[i or 1] if p then return unpack(p) end end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha() return self.alpha end
function Frame:SetScale(s) self.scale = s end
function Frame:GetFrameLevel() return self.level end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetLeft() return 100 end
function Frame:IsMouseOver() return MOUSE_OVER end
function Frame:SetTexture(t) self.texture = t end
function Frame:SetRotation(r) self.rotation = r end
function Frame:DrawBlob(id) self.blobs = self.blobs or {} self.blobs[#self.blobs + 1] = id end
function Frame:DrawNone() self.blobs = {} end

_G.CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
_G.UIParent = New("Frame", "UIParent") UIParent.w, UIParent.h = 1920, 1080
_G.SlashCmdList = {}
_G.print = function() end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.GetCursorPosition = function() return 100 + 56 + 75, 0 end
_G.IsMouseButtonDown = function() return true end
_G.IsPlayerMoving = function() return MOVING end
_G.GetPlayerFacing = function() return 1.5 end
_G.GetCVarBool = function() return true end
_G.UnitExists = function(u) return u == "party1" end
local cvarWrites = {}
_G.SetCVar = function(k, v) cvarWrites[#cvarWrites + 1] = k .. "=" .. tostring(v) end
-- Blizzard's map and panel code: must never be called
local touched = {}
for _, name in ipairs({ "ShowUIPanel", "HideUIPanel", "ToggleWorldMap", "UpdateUIPanelPositions" }) do
    _G[name] = function() touched[#touched + 1] = name end
end
_G.WorldMapFrame = setmetatable({}, { __index = function(_, k) touched[#touched + 1] = "WorldMapFrame." .. k end,
    __newindex = function(_, k) touched[#touched + 1] = "WorldMapFrame." .. k .. "=" end })

local zone = 1424
local function Pos(x, y) return { GetXY = function() return x, y end } end
_G.C_Map = {
    GetBestMapForUnit = function() return zone end,
    GetMapInfo = function(id) return { name = id == 1424 and "Hillsbrad Foothills" or "Alterac", parentMapID = 1415 } end,
    GetMapArtLayers = function(id) return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end,
    GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end,
    GetPlayerMapPosition = function(id, unit)
        if unit == "player" then return Pos(0.5, 0.5) elseif unit == "party1" then return Pos(0.6, 0.4) end
    end,
    GetMapLinksForMap = function() return { { position = Pos(0.8, 0.1), atlasName = "MagePortalAlliance", name = "Portal" } } end,
    GetUserWaypointPositionForMap = function() return Pos(0.3, 0.7) end,
}
-- the places Blizzard's map shows
_G.Enum = { FlightPathFaction = { Neutral = 0, Horde = 1, Alliance = 2 } }
_G.UnitFactionGroup = function() return "Horde" end
_G.UnitName = function(u) return u == "party1" and "Thrall" or "you" end
_G.C_Texture = { GetAtlasInfo = function(n) if n == "Missing" then return nil end return { width = 21, height = 18 } end }
_G.C_TaxiMap = {
    ShouldMapShowTaxiNodes = function() return true end,
    GetTaxiNodesForMap = function() return {
        { position = Pos(0.2, 0.2), atlasName = "TaxiNode_Horde", name = "Tarren Mill", faction = 1 },
        { position = Pos(0.8, 0.8), atlasName = "TaxiNode_Alliance", name = "Southshore", faction = 2 },
        { position = Pos(0.7, 0.3), atlasName = "TaxiNode_Neutral", name = "Somewhere", faction = 0, isUndiscovered = true },
    } end,
}
_G.C_EncounterJournal = { GetDungeonEntrancesForMap = function() return { { position = Pos(0.45, 0.2), atlasName = "Dungeon", name = "Durnholde" } } end }
_G.C_AreaPoiInfo = {
    GetAreaPOIForMap = function() return { 7, 8 } end,
    GetAreaPOIInfo = function(_, id)
        if id == 7 then return { position = Pos(0.35, 0.55), atlasName = "Missing", textureIndex = 41, name = "Inn" } end
        return { position = Pos(2, 2), atlasName = "Taxi", name = "Off the map" }
    end,
}
_G.C_Minimap = { GetPOITextureCoords = function() return 0, 0.1, 0, 0.1 end }
_G.C_QuestLine = {
    RequestQuestLinesForMap = function() QUESTLINES_ASKED = (QUESTLINES_ASKED or 0) + 1 end,
    GetAvailableQuestLines = function() return { { questID = 21, x = 0.6, y = 0.6, questName = "Helcular's Revenge" } } end,
}
_G.C_DeathInfo = { GetCorpseMapPosition = function() return nil end }
_G.C_VignetteInfo = {
    GetVignettes = function() return { "v1" } end,
    GetVignetteInfo = function() return { atlasName = "VignetteKill", name = "Big Mossman", onWorldMap = true } end,
    GetVignettePosition = function() return Pos(0.52, 0.52) end,
}
_G.C_MapExplorationInfo = { GetExploredMapTextures = function()
    return { { textureWidth = 300, textureHeight = 200, offsetX = 100, offsetY = 50, fileDataIDs = { 1, 2 } } }
end }
_G.C_QuestLog = {
    GetQuestsOnMap = function() return { { questID = 11, x = 0.4, y = 0.4 }, { questID = 12, x = 0.55, y = 0.6 } } end,
    IsComplete = function(id) return id == 12 end,
}

local ns = {}
assert(loadfile("Pure.lua"))("FloatingMap", ns)
assert(loadfile("Route.lua"))("FloatingMap", ns)
assert(loadfile("OpenMapLend.lua"))("FloatingMap", ns)
assert(loadfile("Card.lua"))("FloatingMap", ns)
local events
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f end end
FloatingMapDB = { cvars = { miniWorldMap = "1", questLogOpen = "1" }, on = true, opacity = 0.8 }
events.scripts.OnEvent(events, "ADDON_LOADED", "FloatingMap")
assert(#cvarWrites == 0 and FloatingMapDB.cvars == nil, "Blizzard's map settings never written; the old note dropped")
events.scripts.OnEvent(events, "PLAYER_LOGIN")
assert(not FloatingMapAPI.IsShown(), "closed until asked")

FloatingMap_Toggle()
local card = FloatingMapCard
assert(card and card:IsShown(), "opens")
local cw, ch = ns.P.CardSize(520, 340)
assert(card.w == cw and card.h == ch, "card size")
local body
for _, f in ipairs(frames) do if f.parent == card and body == nil and f.kind == "Frame" and rawget(f, "name") == nil then body = f end end
for _ = 1, 3 do card.scripts.OnUpdate(card, 1 / 60) end
assert(card.title.text == "Hillsbrad Foothills", "the zone's name")
local tiles, overlays = 0, 0
for _, f in ipairs(frames) do
    if f.kind == "Texture" and type(rawget(f, "texture")) == "number" then
        if f.texture > 1000 and f.shown then tiles = tiles + 1 elseif f.texture <= 2 and f.shown then overlays = overlays + 1 end
    end
end
assert(tiles == 12, "12 art tiles, got " .. tiles)
assert(overlays == 2, "2 explored tiles, got " .. overlays)
local blob
for _, f in ipairs(frames) do if f.kind == "QuestPOIFrame" then blob = f end end
assert(blob and #blob.blobs == 1 and blob.blobs[1] == 11, "the unfinished quest's area drawn")
-- the places: flight masters (not the other side's), a dungeon, a point of interest (its file when
-- its atlas is missing), a portal, a quest to pick up, your map pin, a rare; one off the map left out
local placed, files, dim = 0, 0, 0
for _, f in ipairs(frames) do
    local look = rawget(f, "look")
    if f.kind == "Texture" and look and f.shown and not look.sub then   -- (quests and party: Blizzard's looks, sub-layered)
        placed = placed + 1
        if look.file then files = files + 1 end
        if look.dim then dim = dim + 1 end
        assert(look.name ~= "Southshore", "the other side's flight master left out")
    end
end
assert(placed == 8, "places drawn: " .. placed)
assert(files == 1 and dim == 1, "a file icon, one dim flight master")
assert(QUESTLINES_ASKED == 1, "quests to pick up asked for with the zone")
local arrow
for _, f in ipairs(frames) do
    local atlas = rawget(f, "calls") and f.calls.SetAtlas
    if atlas and atlas[1] == "UI-WorldMapArrow" then arrow = f end   -- (Blizzard's map arrow)
end
assert(arrow and arrow.shown and rawget(arrow, "rotation") == 1.5, "you, facing")
-- opacity, moving
MOUSE_OVER, MOVING = false, true
for _ = 1, 120 do card.scripts.OnUpdate(card, 1 / 60) end
assert(math.abs(card.alpha - 0.8 * 0.6) < 0.02, "faded while moving: " .. card.alpha)
assert(body.alpha == 1, "the whole card faded as one, nothing inside on its own")
MOUSE_OVER = true
for _ = 1, 120 do card.scripts.OnUpdate(card, 1 / 60) end
assert(math.abs(card.alpha - 0.8) < 0.02, "mouse on it: its opacity")
-- Frame Gambit: its rule's alpha on FloatingMapFade multiplies the card's own, the whole card
local fade = FloatingMapFade
assert(fade and fade.parent == card, "Frame Gambit's target, over the card")
fade:SetAlpha(0.5)
card.scripts.OnUpdate(card, 1 / 60)
assert(math.abs(card.alpha - 0.4) < 0.02, "a 50% rule halves its 80%: " .. card.alpha)
fade:SetAlpha(0)
card.scripts.OnUpdate(card, 1 / 60)
assert(card.alpha == 0, "a 0% rule hides all of it")
fade:SetAlpha(1)
card.scripts.OnUpdate(card, 1 / 60)
local rows = {}
for _, f in ipairs(frames) do local k = rawget(f, "key") if k then rows[k] = f end end
-- a tap (the pad's cursor: the button may not read as held a frame later) sets it at once
IsMouseButtonDown = function() return false end
rows.opacity.scripts.OnMouseDown(rows.opacity, "LeftButton")
assert(math.abs(FloatingMapDB.opacity - 0.6) < 0.01, "a tap sets the line")
card.scripts.OnUpdate(card, 1 / 60)
rows.opacity.scripts.OnMouseUp(rows.opacity)
IsMouseButtonDown = function() return true end
-- standing still: nothing placed again
local function Points() local n = 0 for _, f in ipairs(frames) do n = n + #f.points end return n end
local seen = {}
local count = 0
local SetPoint = Frame.SetPoint
Frame.SetPoint = function(self, ...) count = count + 1 return SetPoint(self, ...) end
card.scripts.OnUpdate(card, 1 / 60)
count = 0
for _ = 1, 10 do card.scripts.OnUpdate(card, 1 / 60) end
assert(count <= 10, "standing still: at most the label each frame, got " .. count)
Frame.SetPoint = SetPoint
-- zoom
local view
for _, f in ipairs(frames) do if f.scripts.OnMouseWheel and not rawget(f, "key") then view = f end end
local drawn = #blob.blobs
blob.blobs = {}
view.scripts.OnMouseWheel(view, 1)
assert(FloatingMapDB.zoom > 1, "wheel zooms in")
card.scripts.OnUpdate(card, 1 / 60)
card.scripts.OnUpdate(card, 1 / 60)
assert(#blob.blobs == drawn, "a new zoom draws the quest areas again")
-- the name of what's under the cursor: the mouse, or the pad's cursor in gamepad mode, the same.
-- (the mock view: 100 x 100, its left at 100, its top at 0; the art 150 x 100 from -25: Tarren Mill
-- at 0.2, 0.2 is at 5, 20 in the view)
Frame.GetTop = function() return 0 end
FloatingMapDB.zoom = 1
local function Named()
    for _, f in ipairs(frames) do
        if f.kind == "FontString" and f.shown and rawget(f, "text") == "Tarren Mill" then return true end
    end
    return false
end
for _, padUI in ipairs({ false, true }) do
    _G.InputUtil = { IsGamepadUIEnabled = function() return padUI end }
    MOUSE_OVER = true
    GetCursorPosition = function() return 100 + 6, -21 end
    card.scripts.OnUpdate(card, 1 / 60)
    assert(Named(), "the flight master named under the cursor (gamepad mode " .. tostring(padUI) .. ")")
    GetCursorPosition = function() return 100 + 60, -90 end
    card.scripts.OnUpdate(card, 1 / 60)
    assert(not Named(), "nothing named away from it")
end
MOUSE_OVER = false
GetCursorPosition = function() return 100 + 56 + 75, 0 end
-- a loading screen: no map at all, no error, nothing drawn
zone = nil
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
card.scripts.OnUpdate(card, 1 / 60)
assert(card.title.text == "", "no map: no name")
zone = 1424
events.scripts.OnEvent(events, "PLAYER_ENTERING_WORLD")
card.scripts.OnUpdate(card, 1 / 60)
assert(card.title.text == "Hillsbrad Foothills", "back")
-- moving inside the zone: the art isn't drawn again
local sets = 0
local SetTexture = Frame.SetTexture
Frame.SetTexture = function(self, t) sets = sets + 1 return SetTexture(self, t) end
events.scripts.OnEvent(events, "NEW_WMO_CHUNK")
events.scripts.OnEvent(events, "ZONE_CHANGED")
card.scripts.OnUpdate(card, 1 / 60)
assert(sets == 0, "a move inside the zone redraws nothing, got " .. sets)
Frame.SetTexture = SetTexture
-- a new zone
zone = 1416
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")
card.scripts.OnUpdate(card, 1 / 60)
assert(card.title.text == "Alterac", "follows you to the next zone")
-- closed, and remembered
FloatingMap_Toggle()
assert(not card:IsShown() and FloatingMapDB.shown == false, "closes")
SlashCmdList.FLOATINGMAP("")
assert(card:IsShown() and FloatingMapDB.shown == true, "/fmap opens")
SlashCmdList.FLOATINGMAP("reset")
assert(FloatingMapDB.zoom == 1 and FloatingMapDB.opacity == 1, "reset")


-- OpenMap installed: its map lent to the card while its world map is closed
local om = { lent = false, calls = {} }
_G.OpenMapAPI = om
function om.WorldFromMap(id, x, y) return 0.2 + 0.1 * x, 0.3 + 0.1 * y end
function om.WorldSize() return 10000, 6000 end
function om.IsLent() return om.lent end
function om.LendArt(view, level)
    if not om.built then return nil, "not built yet" end
    if om.mapOpen then return nil, "the world map is open" end
    om.lent = true om.view, om.level = view, level return 700
end
function om.LentView(u, v, k) om.u, om.v, om.k = u, v, k end
function om.ReturnArt() om.lent = false om.returned = (om.returned or 0) + 1 end
om.shows = {}
function om.LentShows(kind) return om.shows[kind] or false end
FloatingMapDB.zoom = 1
events.scripts.OnEvent(events, "ZONE_CHANGED_NEW_AREA")      -- (the zone's rectangle on OpenMap's world)
for _ = 1, 70 do card.scripts.OnUpdate(card, 1 / 60) end
local said
print = function(m) said = m end
SlashCmdList.FLOATINGMAP("why")
assert(not om.lent and said and said:find("open M once"), "not built yet: /fmap why says so")
om.built = true
for _ = 1, 70 do card.scripts.OnUpdate(card, 1 / 60) end    -- (lent within a second)
assert(om.lent and om.view, "OpenMap's map lent to the card")
SlashCmdList.FLOATINGMAP("why")
assert(said:find("on the card"), "/fmap why: on the card")
local function TilesShown()
    local n = 0
    for _, f in ipairs(frames) do if f.kind == "Texture" and type(rawget(f, "texture")) == "number" and rawget(f, "texture") > 1000 and f.shown then n = n + 1 end end
    return n
end
assert(TilesShown() == 0, "our own tiles put away under it")
-- the view handed to OpenMap: the zone point at the centre on its world
assert(om.u and math.abs(om.u - (0.2 + 0.1 * 0.5)) < 0.02 and math.abs(om.v - (0.3 + 0.1 * 0.5)) < 0.02, "centred on you on OpenMap's world")
-- OpenMap's own quest and flight icons on its map: ours left out, never two for one thing
local function QuestMarksShown()
    local n = 0
    for _, f in ipairs(frames) do
        -- (Blizzard's quest badge: sub-layer 5)
        local look = rawget(f, "look")
        if f.kind == "Texture" and look and look.sub == 5 and f.shown then n = n + 1 end
    end
    return n
end
local function FlightsShown()
    local n = 0
    for _, f in ipairs(frames) do
        local look = rawget(f, "look")
        if f.kind == "Texture" and look and look.kind == "flight" and f.shown then n = n + 1 end
    end
    return n
end
for _ = 1, 3 do card.scripts.OnUpdate(card, 1 / 60) end
local ownQuests, ownFlights = QuestMarksShown(), FlightsShown()
assert(ownQuests > 0 and ownFlights > 0, "ours, while OpenMap's map has none of its own")
om.shows.quests, om.shows.flight = true, true
for _ = 1, 70 do card.scripts.OnUpdate(card, 1 / 60) end
assert(FlightsShown() == 0, "OpenMap shows its flight masters: ours left out")
assert(QuestMarksShown() < ownQuests, "OpenMap shows its quests: ours left out")
om.shows.quests, om.shows.flight = false, false
for _ = 1, 70 do card.scripts.OnUpdate(card, 1 / 60) end
assert(FlightsShown() == ownFlights, "back when OpenMap's are gone")
-- the wheel zooms out past the zone with OpenMap's map round it, down to the whole world
local k1 = om.k
for _ = 1, 30 do view.scripts.OnMouseWheel(view, -1) end
card.scripts.OnUpdate(card, 1 / 60)
assert(om.k < k1 * 0.5, "zoomed out past the zone: " .. tostring(om.k) .. " vs " .. tostring(k1))
assert(FloatingMapDB.zoom < 1, "the zoom kept below the zone's own")
FloatingMapDB.zoom = 1
card.scripts.OnUpdate(card, 1 / 60)
-- the world map opens: OpenMap took it back; our art comes back
om.lent, om.mapOpen = false, true
card.scripts.OnUpdate(card, 1 / 60)
card.scripts.OnUpdate(card, 1 / 60)
assert(TilesShown() == 12, "our own tiles back when OpenMap takes its map")
om.mapOpen = false
for _ = 1, 20 do card.scripts.OnUpdate(card, 1 / 60) end
assert(om.lent, "lent again a moment after it's free")
-- the source circles (with OpenMap: Blizzard, OpenMap): a click on Blizzard's hands OpenMap's map back
-- (never borrowed again), a click on OpenMap's takes it again. (tests/Sources.lua has the rest)
local function Dot(key)
    for _, f in ipairs(frames) do if f.kind == "Button" and rawget(f, "key") == key then return f end end
end
local blizzard, openmap = Dot("blizzard"), Dot("openmap")
assert(blizzard and openmap and blizzard.shown and openmap.shown, "two circles: Blizzard, OpenMap")
assert(FloatingMapAPI.Source() == "openmap", "OpenMap's map on the card")
blizzard.scripts.OnClick(blizzard)
for _ = 1, 70 do card.scripts.OnUpdate(card, 1 / 60) end
assert(not om.lent and FloatingMapDB.source == "blizzard" and FloatingMapAPI.Source() == "blizzard", "Blizzard's map: OpenMap's handed back")
assert(TilesShown() == 12, "Blizzard's map: the zone's own art")
openmap.scripts.OnClick(openmap)
card.scripts.OnUpdate(card, 1 / 60)
assert(om.lent and FloatingMapDB.source == "openmap" and FloatingMapAPI.Source() == "openmap", "OpenMap's map again")
om.returned = nil
-- closing the card keeps OpenMap's map (hidden with it): it opens again at once, nothing redrawn
local lends = 0
local lendArt = om.LendArt
om.LendArt = function(...) lends = lends + 1 return lendArt(...) end
local sets = 0
local SetTexture0 = Frame.SetTexture
-- (the zone's own art tiles drawn: their files are numbers over 1000 in this mock)
Frame.SetTexture = function(self, t) if type(t) == "number" and t > 1000 then sets = sets + 1 end return SetTexture0(self, t) end
FloatingMap_Toggle()
assert(om.lent and not om.returned, "the card closing keeps OpenMap's map")
FloatingMap_Toggle()
assert(card:IsShown() and om.lent and lends == 0 and sets == 0, "open again at once: nothing borrowed or drawn again")
-- the world map opened meanwhile (OpenMap took its map): borrowed again as the card opens, before a frame
FloatingMap_Toggle()
om.lent = false
FloatingMap_Toggle()
assert(om.lent and lends == 1, "borrowed again as it opens")
card.scripts.OnUpdate(card, 1 / 60)
assert(TilesShown() == 0 and sets == 0, "no flash of the zone's own art")
Frame.SetTexture = SetTexture0
om.LendArt = lendArt
for _ = 1, 3 do card.scripts.OnUpdate(card, 1 / 60) end

-- a drag inside the map pans it; the card stays where it is; it eases back to you after
local cardPoints = #card.points
local before = om.u
MOUSE_OVER = true
GetCursorPosition = function() return 150, -50 end
view.scripts.OnMouseDown(view, "LeftButton")
GetCursorPosition = function() return 130, -50 end   -- (20 px left: the map moves left, the centre right)
card.scripts.OnUpdate(card, 1 / 60)
view.scripts.OnMouseUp(view, "LeftButton")
card.scripts.OnUpdate(card, 1 / 60)
assert(om.u > before, "the drag panned the map")
assert(#card.points == cardPoints and not card.calls.StartMoving, "the card itself didn't move")
assert(rawget(view, "scripts").OnDragStart == nil, "a drag inside never moves the card")
MOUSE_OVER = false
for _ = 1, 60 * 8 do card.scripts.OnUpdate(card, 1 / 60) end
assert(math.abs(om.u - before) < 0.002, "back on you a few seconds after")
-- only the name's band moves the card
local handle
for _, f in ipairs(frames) do if f.scripts.OnDragStart and f ~= view then handle = f end end
handle.scripts.OnDragStart(handle)
assert(card.calls.StartMoving, "the name's band moves the card")
handle.scripts.OnDragStop(handle)
_G.OpenMapAPI = nil

-- one grip sizes the card, both ways: the lower right corner; its beads only while on the map
local grips = {}
for _, f in ipairs(frames) do
    if f.scripts.OnMouseDown and f.scripts.OnEnter and f ~= view then
        card.calls.StartSizing = nil
        f.scripts.OnMouseDown(f, "LeftButton")
        if card.calls.StartSizing then grips[#grips + 1] = card.calls.StartSizing[1] end
        f.scripts.OnMouseUp(f, "LeftButton")
    end
end
assert(#grips == 1 and grips[1] == "BOTTOMRIGHT", "one grip, the lower right corner: " .. table.concat(grips, ","))
local hint
for _, f in ipairs(frames) do
    local n = 0
    for _, c in ipairs(frames) do if c.parent == f and c.kind == "Texture" then n = n + 1 end end
    if n == 12 and f.kind == "Frame" then hint = f end      -- (six beads, each on a dark one)
end
assert(hint, "the corner's beads")
MOUSE_OVER = false
for _ = 1, 120 do card.scripts.OnUpdate(card, 1 / 60) end
assert(hint.alpha < 0.01, "the beads hidden off the map")
MOUSE_OVER = true
for _ = 1, 60 do card.scripts.OnUpdate(card, 1 / 60) end
assert(hint.alpha > 0.5, "the beads on the map")
MOUSE_OVER = false
assert(#touched == 0, "Blizzard's map touched: " .. table.concat(touched, ", "))
io.write("FloatingMap smoke: ok\n")
