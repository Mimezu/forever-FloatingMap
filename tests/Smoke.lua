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
assert(loadfile("Card.lua"))("FloatingMap", ns)
local events
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f end end
FloatingMapDB = { cvars = { miniWorldMap = "1", questLogOpen = "1" }, on = true, opacity = 0.8 }
events.scripts.OnEvent(events, "ADDON_LOADED", "FloatingMap")
assert(#cvarWrites == 2 and FloatingMapDB.cvars == nil, "the old version's map settings given back, once")
events.scripts.OnEvent(events, "PLAYER_LOGIN")
assert(not FloatingMapAPI.IsShown(), "closed until asked")

FloatingMap_Toggle()
local card = FloatingMapCard
assert(card and card:IsShown(), "opens")
local cw, ch = ns.P.CardSize(520, 340)
assert(card.w == cw and card.h == ch, "card size")
local body
for _, f in ipairs(frames) do if f.parent == card and body == nil and f.kind == "Frame" then body = f end end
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
local arrow
for _, f in ipairs(frames) do if rawget(f, "texture") == "Interface\\Minimap\\MinimapArrow" then arrow = f end end
assert(arrow and arrow.shown and rawget(arrow, "rotation") == 1.5, "you, facing")
-- opacity, moving
MOUSE_OVER, MOVING = false, true
for _ = 1, 120 do card.scripts.OnUpdate(card, 1 / 60) end
assert(math.abs(body.alpha - 0.8 * 0.6) < 0.02, "faded while moving: " .. body.alpha)
assert(card.alpha == 1, "the card's own alpha left to Frame Gambit")
MOUSE_OVER = true
for _ = 1, 120 do card.scripts.OnUpdate(card, 1 / 60) end
assert(math.abs(body.alpha - 0.8) < 0.02, "mouse on it: its opacity")
card:SetAlpha(0.5)   -- (a Frame Gambit rule)
card.scripts.OnUpdate(card, 1 / 60)
assert(card.alpha == 0.5, "a Frame Gambit rule on the card is never overwritten")
local rows = {}
for _, f in ipairs(frames) do local k = rawget(f, "key") if k then rows[k] = f end end
rows.opacity.scripts.OnMouseDown(rows.opacity, "LeftButton")
card.scripts.OnUpdate(card, 1 / 60)
assert(math.abs(FloatingMapDB.opacity - 0.6) < 0.01, "opacity dragged")
rows.opacity.scripts.OnMouseUp(rows.opacity)
-- zoom
local view
for _, f in ipairs(frames) do if f.scripts.OnMouseWheel and not rawget(f, "key") then view = f end end
view.scripts.OnMouseWheel(view, 1)
assert(FloatingMapDB.zoom > 1, "wheel zooms in")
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

assert(#touched == 0, "Blizzard's map touched: " .. table.concat(touched, ", "))
io.write("FloatingMap smoke: ok\n")
