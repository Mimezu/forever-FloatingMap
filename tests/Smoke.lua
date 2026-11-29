-- lua5.1 tests/Smoke.lua (from the addon's folder): Core.lua run against a mock world map, start to
-- finish: floating on open, the log handing it back, the lines, sizing, on and off
local frames = {}
local Frame = {}
local function New(kind, name, parent)
    local f = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, hooks = {},
        w = 100, h = 100, points = {}, alpha = 1, level = parent and (parent.level or 0) + 1 or 1, scale = 1 }, Frame)
    frames[#frames + 1] = f
    return f
end
Frame.__index = function(t, k)
    local m = rawget(Frame, k)
    if m then return m end
    return function() end      -- every other method: nothing
end
function Frame:Show() if not self.shown then self.shown = true self:Fire("OnShow") end end
function Frame:Hide() if self.shown then self.shown = false self:Fire("OnHide") end end
function Frame:SetShown(on) if on then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:SetScript(n, fn) self.scripts[n] = fn end
function Frame:GetScript(n) return self.scripts[n] end
function Frame:HookScript(n, fn) self.hooks[n] = self.hooks[n] or {} table.insert(self.hooks[n], fn) end
function Frame:Fire(n, ...)
    if self.scripts[n] then self.scripts[n](self, ...) end
    for _, fn in ipairs(self.hooks[n] or {}) do fn(self, ...) end
end
function Frame:CreateTexture() return New("Texture", nil, self) end
function Frame:CreateFontString() local fs = New("FontString", nil, self) fs.SetText = function(s, t) s.text = t end return fs end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:SetHeight(h) self.h = h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetSize() return self.w, self.h end
function Frame:SetPoint(...) table.insert(self.points, { ... }) end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetNumPoints() return #self.points end
function Frame:GetPoint(i) local p = self.points[i or 1] if p then return unpack(p) end end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha() return self.alpha end
function Frame:GetFrameLevel() return self.level end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetScale() return self.scale end
function Frame:SetScale(s) self.scale = s end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetLeft() return 100 end
function Frame:IsMouseOver() return MOUSE_OVER end
function Frame:IsProtected() return false end
function Frame:IsClampedToScreen() return false end

local function hooksecurefunc(a, b, c)
    local t, name, fn = a, b, c
    if type(a) == "string" then t, name, fn = _G, a, b end
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
end
_G.hooksecurefunc = hooksecurefunc
_G.CreateFrame = function(kind, name, parent) return New(kind, name, parent) end
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false end
local cvars = { miniWorldMap = "0", questLogOpen = "1" }
_G.GetCVar = function(k) return cvars[k] end
_G.SetCVar = function(k, v) cvars[k] = tostring(v) end
_G.GetCursorPosition = function() return 100 + 56 + 75, 0 end   -- the middle of a line
_G.IsMouseButtonDown = function() return true end
_G.IsPlayerMoving = function() return MOVING end
_G.C_Map = { GetMapInfo = function(id) return { name = "Hillsbrad Foothills" } end }
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.UIParent = New("Frame", "UIParent") UIParent.w, UIParent.h = 1920, 1080
_G.SlashCmdList = {}
_G.print = function() end
local printed = {}

-- the world map, as Blizzard builds it
local map = New("Frame", "WorldMapFrame", UIParent)
map.shown = false
map.minimizedWidth, map.minimizedHeight, map.questLogWidth = 702, 534, 333
map.ScrollContainer = New("ScrollFrame", nil, map)
map.ScrollContainer:SetPoint("TOPLEFT", "spacer", "BOTTOMLEFT", 0, 0)
map.ScrollContainer.OnCanvasSizeChanged = function() REFITS = (REFITS or 0) + 1 end
map.BorderFrame = New("Frame", nil, map)
map.BorderFrame.Bg = New("Texture", nil, map)
map.NavBar = New("Frame", nil, map)
map.SidePanelToggle = New("Button", nil, map)
map.overlayFrames = { New("Frame", nil, map), map.NavBar, map.SidePanelToggle }
map.QuestLog = New("Frame", nil, map) map.QuestLog.shown = false
map.IsMaximized = function() return false end
map.GetMapID = function() return 1424 end
map.OnMapChanged = function() end
map.RefreshOverlayFrames = function() end
map.UpdateSpacerFrameAnchoring = function() end
map.Maximize = function() end
map.Minimize = function() end
_G.WorldMapFrame = map
_G.ShowUIPanel = function(f) f:Show() end
_G.HideUIPanel = function(f) f:Hide() end
_G.UpdateUIPanelPositions = function() end
_G.ToggleWorldMap = function() if map:IsShown() then map:Hide() else map:Show() end end

local ns = {}
assert(loadfile("Pure.lua"))("FloatingMap", ns)
assert(loadfile("Core.lua"))("FloatingMap", ns)
local events
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f end end
events:Fire("OnEvent", "ADDON_LOADED", "FloatingMap")
events:Fire("OnEvent", "PLAYER_LOGIN")
assert(cvars.miniWorldMap == "1" and cvars.questLogOpen == "0", "M opens it windowed, no log")
assert(FloatingMapDB.cvars.questLogOpen == "1", "the old choice kept")

-- open: floating
ShowUIPanel(map)
assert(FloatingMapAPI.IsActive(), "floats on open")
assert(not map.BorderFrame:IsShown() and not map.NavBar:IsShown(), "chrome hidden")
local P = ns.P
local cw, ch = P.CardSize(760, 500)
assert(map.w == cw and map.h == ch, "card size " .. map.w .. "x" .. map.h)
assert(map.ScrollContainer.points[1][2] == map, "map content inside the card")
assert(REFITS and REFITS > 0, "refit")
-- a frame: the name, the lines, the alpha
local top
for _, f in ipairs(frames) do if f.parent == map and f.scripts.OnUpdate then top = f end end
assert(top and top.title.text == "Hillsbrad Foothills", "zone name")
MOUSE_OVER = false MOVING = true
for _ = 1, 120 do top.scripts.OnUpdate(top, 1 / 60) end
assert(math.abs(map.alpha - 0.6) < 0.02, "faded while moving: " .. map.alpha)
map:SetAlpha(0.5)      -- Blizzard's own fade: put back
assert(math.abs(map.alpha - 0.6) < 0.02, "Blizzard's fade overruled")
MOUSE_OVER = true
for _ = 1, 120 do top.scripts.OnUpdate(top, 1 / 60) end
assert(map.alpha > 0.98, "mouse on it: full")
-- drag the opacity line to its middle
local opacityRow
for _, f in ipairs(frames) do if f.key == "opacity" then opacityRow = f end end
opacityRow.scripts.OnMouseDown(opacityRow, "LeftButton")
top.scripts.OnUpdate(top, 1 / 60)
assert(math.abs(FloatingMapDB.opacity - 0.6) < 0.01, "opacity dragged: " .. FloatingMapDB.opacity)
opacityRow.scripts.OnMouseUp(opacityRow)
opacityRow.scripts.OnMouseWheel(opacityRow, 1)
assert(math.abs(FloatingMapDB.opacity - 0.65) < 0.01, "wheel")
-- Blizzard re-sizing it: put back
map:SetSize(702, 534)
assert(map.w == cw, "size held")

-- L: the log beside it hands the map back
map.QuestLog:Show()
assert(not FloatingMapAPI.IsActive(), "log: not floating")
assert(map.BorderFrame:IsShown() and map.NavBar:IsShown(), "chrome back")
assert(map.ScrollContainer.points[1][2] == "spacer", "content anchors back")
assert(map.w == 702 + 333, "Blizzard's size back")
map.QuestLog:Hide()
assert(FloatingMapAPI.IsActive(), "log gone: floating again")

-- closed and opened
HideUIPanel(map)
ShowUIPanel(map)
assert(FloatingMapAPI.IsActive(), "floats again")

-- off and on
FloatingMap_Toggle()
assert(not FloatingMapAPI.IsActive() and map:IsShown(), "off: plain map, open")
assert(cvars.questLogOpen == "1", "old choice back")
assert(map.BorderFrame:IsShown(), "chrome back when off")
FloatingMap_Toggle()
assert(FloatingMapAPI.IsActive(), "on again")
SlashCmdList.FLOATINGMAP("reset")
assert(FloatingMapDB.opacity == 1, "reset")
print = _G.print
io.write("FloatingMap smoke: ok\n")
